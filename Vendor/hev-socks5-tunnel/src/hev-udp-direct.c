/*
 ============================================================================
 Name        : hev-udp-direct.c
 Description : UDP straight to the network, without the socks5 server.
               Added for ZapretiOS, see CHANGES-ZAPRETIOS.md.
 ============================================================================
 */

/*
 * One flow is one source address and port of an app, with one socket of ours.
 * That socket is never connected: it sends to every peer the app talks to, and
 * whatever arrives on it, from any peer, goes back to the app. This is what
 * STUN and ICE need to connect a call.
 *
 * Datagrams going out are sent right where lwIP delivers them. Datagrams coming
 * in are read by a single task for all flows, so a flow costs a few hundred
 * bytes instead of a task with its own stack. A datagram that cannot be sent
 * now is dropped, as any router does.
 */

#ifdef __APPLE__

#include <errno.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/event.h>
#include <sys/socket.h>

#include <lwip/icmp.h>
#include <lwip/icmp6.h>
#include <lwip/inet_chksum.h>
#include <lwip/ip.h>
#include <lwip/udp.h>

#include <hev-task.h>
#include <hev-memory-allocator.h>

#include "hev-list.h"
#include "hev-config.h"
#include "hev-logger.h"
#include "hev-compiler.h"

#include "hev-udp-direct.h"

#define EVENT_BATCH 32
#define RECV_BATCH 16
#define DATAGRAM_MAX 65535

typedef struct _Flow Flow;

struct _Flow
{
    HevListNode node;
    struct udp_pcb *pcb;
    uint64_t active; /* ms */
    unsigned int generation;
    int fd;
    int family;
};

static int mode;
static int running;
static int kq = -1;
static int flow_count;
static HevTask *task;
static HevTaskMutex *mutex;
/* The least recently active flow comes first. */
static HevList flows;
/* Shared by all flows: nothing is kept in it between two datagrams. */
static uint8_t *buffer;
/* Goes up with every network change. */
static atomic_uint generation;

static uint64_t
now_ms (void)
{
    /* Goes on while the device sleeps, so flows also expire then. */
    return clock_gettime_nsec_np (CLOCK_MONOTONIC_RAW) / 1000000;
}

static void
flow_close (Flow *self)
{
    /* Closing also takes it out of the kqueue. */
    if (self->fd >= 0)
        close (self->fd);
    self->fd = -1;
}

static int
flow_open (Flow *self)
{
    struct kevent event;

    self->generation = atomic_load (&generation);
    self->fd = socket (self->family, SOCK_DGRAM, 0);
    if (self->fd < 0) {
        LOG_W ("udp direct socket (%s)", strerror (errno));
        return -1;
    }

    EV_SET (&event, self->fd, EVFILT_READ, EV_ADD, 0, 0, self);
    if ((fcntl (self->fd, F_SETFL, O_NONBLOCK) < 0) ||
        (fcntl (self->fd, F_SETFD, FD_CLOEXEC) < 0) ||
        (kevent (kq, &event, 1, NULL, 0, NULL) < 0)) {
        flow_close (self);
        return -1;
    }

    return 0;
}

static void
flow_free (Flow *self)
{
    hev_list_del (&flows, &self->node);
    flow_count--;
    flow_close (self);
    udp_recv (self->pcb, NULL, NULL);
    udp_remove (self->pcb);
    hev_free (self);
}

static void
flow_touch (Flow *self)
{
    self->active = now_ms ();
    hev_list_del (&flows, &self->node);
    hev_list_add_tail (&flows, &self->node);
}

static Flow *
flow_first (void)
{
    HevListNode *node = hev_list_first (&flows);

    return node ? container_of (node, Flow, node) : NULL;
}

/* Multicast, broadcast and addresses that only mean something on one device. */
static int
is_local_only (const ip_addr_t *dest)
{
    if (IP_IS_V6 (dest)) {
        const ip6_addr_t *a = ip_2_ip6 (dest);

        return ip6_addr_isany (a) || ip6_addr_ismulticast (a) ||
               ip6_addr_islinklocal (a) || ip6_addr_isipv4mappedipv6 (a) ||
               ip6_addr_isloopback (a);
    } else {
        unsigned int first = ip4_addr1 (ip_2_ip4 (dest));

        return first == 0 || first == 127 || first >= 224;
    }
}

/*
 * QUIC (443, 80) stays off so browsers use TCP, where the bypass works. Plain
 * DNS (53) would go around the encrypted DNS.
 */
static int
is_refused (const ip_addr_t *dest, u16_t port)
{
    return (mode != HEV_UDP_DIRECT_ON) || (port == 443) || (port == 80) ||
           (port == 53) || (port == 0) || is_local_only (dest);
}

/*
 * Answers the datagram lwIP is delivering now with "port unreachable", so the
 * app tries TCP at once instead of waiting. lwIP's own function would send it
 * from the netif's address, 127.0.0.1, which the system drops: it has to come
 * from the address the app was talking to.
 */
static void
send_unreachable (struct pbuf *p)
{
    const ip_addr_t *app = ip_current_src_addr ();
    const ip_addr_t *dest = ip_current_dest_addr ();
    struct netif *netif = ip_current_netif ();
    int hlen = ip_current_header_tot_len () + UDP_HLEN;
    int is_v6 = ip_current_is_v6 ();
    struct icmp_hdr *hdr; /* ICMPv6 has the same first 8 bytes. */
    struct pbuf *q;
    int len;

    if (is_local_only (dest) || pbuf_header_force (p, hlen))
        return;

    /* The headers are what the system matches with the app's socket. */
    len = LWIP_MIN (p->tot_len, hlen + 8);
    q = pbuf_alloc (PBUF_IP, sizeof (*hdr) + len, PBUF_RAM);
    if (!q)
        goto exit;

    hdr = q->payload;
    memset (hdr, 0, sizeof (*hdr));
    pbuf_copy_partial (p, (uint8_t *)q->payload + sizeof (*hdr), len, 0);

    if (is_v6) {
        hdr->type = ICMP6_TYPE_DUR;
        hdr->code = ICMP6_DUR_PORT;
        hdr->chksum = ip6_chksum_pseudo (q, IP6_NEXTH_ICMP6, q->tot_len,
                                         ip_2_ip6 (dest), ip_2_ip6 (app));
        ip6_output_if_src (q, ip_2_ip6 (dest), ip_2_ip6 (app), 64, 0,
                           IP6_NEXTH_ICMP6, netif);
    } else {
        hdr->type = ICMP_DUR;
        hdr->code = ICMP_DUR_PORT;
        hdr->chksum = inet_chksum (hdr, q->len);
        ip4_output_if_src (q, ip_2_ip4 (dest), ip_2_ip4 (app), 64, 0,
                           IP_PROTO_ICMP, netif);
    }
    pbuf_free (q);

exit:
    pbuf_remove_header (p, hlen);
}

static ssize_t
flow_sendto (Flow *self, const void *data, size_t len, const ip_addr_t *dest,
             u16_t port)
{
    union
    {
        struct sockaddr sa;
        struct sockaddr_in v4;
        struct sockaddr_in6 v6;
    } addr;

    memset (&addr, 0, sizeof (addr));
    if (self->family == AF_INET6) {
        addr.v6.sin6_len = sizeof (addr.v6);
        addr.v6.sin6_family = AF_INET6;
        addr.v6.sin6_port = htons (port);
        memcpy (&addr.v6.sin6_addr, ip_2_ip6 (dest)->addr, 16);
    } else {
        addr.v4.sin_len = sizeof (addr.v4);
        addr.v4.sin_family = AF_INET;
        addr.v4.sin_port = htons (port);
        addr.v4.sin_addr.s_addr = ip_2_ip4 (dest)->addr;
    }

    return sendto (self->fd, data, len, 0, &addr.sa, addr.sa.sa_len);
}

/*
 * True if the socket itself is of no more use. Errors about one peer, such as
 * "no route to host", are normal while ICE tries addresses: a new socket would
 * have a new port, and break the peers that do work.
 */
static int
is_dead_socket (int error)
{
    return (error == EPIPE) || (error == ENOTCONN) || (error == EBADF) ||
           (error == ESHUTDOWN) || (error == EADDRNOTAVAIL);
}

/* A datagram from the app. lwIP calls this with the mutex held. */
static void
flow_recv_handler (void *arg, struct udp_pcb *pcb, struct pbuf *p,
                   const ip_addr_t *addr, u16_t port)
{
    /* lwIP keeps the destination of the current datagram here. */
    const ip_addr_t *dest = &pcb->local_ip;
    u16_t dest_port = pcb->local_port;
    const void *data = p->payload;
    Flow *self = arg;
    int i;

    if (is_refused (dest, dest_port)) {
        send_unreachable (p);
        goto exit;
    }

    flow_touch (self);

    if (self->generation != atomic_load (&generation))
        flow_close (self);

    /* Reassembled datagrams are chained. */
    if (p->next) {
        pbuf_copy_partial (p, buffer, p->tot_len, 0);
        data = buffer;
    }

    for (i = 0; i < 2; i++) {
        if ((self->fd < 0) && (flow_open (self) < 0))
            break;
        if (flow_sendto (self, data, p->tot_len, dest, dest_port) >= 0)
            break;
        if (!is_dead_socket (errno))
            break;
        flow_close (self);
    }

exit:
    pbuf_free (p);
}

/* As above, for a pcb without a flow: answers and forgets it. */
static void
refuse_recv_handler (void *arg, struct udp_pcb *pcb, struct pbuf *p,
                     const ip_addr_t *addr, u16_t port)
{
    send_unreachable (p);
    pbuf_free (p);
    udp_recv (pcb, NULL, NULL);
    udp_remove (pcb);
}

void
hev_udp_direct_accept (struct udp_pcb *pcb, const ip_addr_t *dest,
                       u16_t dest_port)
{
    int max = hev_config_get_misc_udp_direct_max_flows ();
    Flow *self;

    /* The datagram itself comes to the handler set here, after we return. */
    udp_recv (pcb, refuse_recv_handler, NULL);
    if (!running || is_refused (dest, dest_port))
        return;

    self = hev_malloc0 (sizeof (Flow));
    if (!self)
        return;

    while (flow_first () && (flow_count >= max))
        flow_free (flow_first ());

    self->fd = -1;
    self->pcb = pcb;
    self->active = now_ms ();
    self->family = IP_IS_V6 (dest) ? AF_INET6 : AF_INET;
    self->generation = atomic_load (&generation);
    hev_list_add_tail (&flows, &self->node);
    flow_count++;
    udp_recv (pcb, flow_recv_handler, self);

    /* It sleeps without a timeout when there are no flows. */
    if (flow_count == 1)
        hev_task_wakeup (task);
}

/* Datagrams from the network, called with the mutex held. */
static void
flow_receive (Flow *self)
{
    int i;

    for (i = 0; i < RECV_BATCH; i++) {
        struct sockaddr_storage from;
        socklen_t from_len = sizeof (from);
        ip_addr_t addr;
        struct pbuf *b;
        ssize_t len;
        u16_t port;

        len = recvfrom (self->fd, buffer, DATAGRAM_MAX, 0,
                        (struct sockaddr *)&from, &from_len);
        if (len < 0) {
            if ((errno == EINTR) || (errno == ECONNREFUSED))
                continue;
            /* The next datagram from the app opens a new one. */
            if ((errno != EAGAIN) && (errno != ENOBUFS))
                flow_close (self);
            return;
        }

        ip_addr_set_zero (&addr);
        if (from_len && (from.ss_family == AF_INET6)) {
            struct sockaddr_in6 *v6 = (struct sockaddr_in6 *)&from;

            IP_SET_TYPE_VAL (addr, IPADDR_TYPE_V6);
            memcpy (ip_2_ip6 (&addr)->addr, &v6->sin6_addr, 16);
            port = ntohs (v6->sin6_port);
        } else if (from_len && (from.ss_family == AF_INET)) {
            struct sockaddr_in *v4 = (struct sockaddr_in *)&from;

            IP_SET_TYPE_VAL (addr, IPADDR_TYPE_V4);
            ip_2_ip4 (&addr)->addr = v4->sin_addr.s_addr;
            port = ntohs (v4->sin_port);
        } else {
            /* No sender: the system took the socket away. */
            flow_close (self);
            return;
        }

        b = pbuf_alloc_reference (buffer, len, PBUF_REF);
        if (!b)
            return;
        udp_sendfrom (self->pcb, b, &addr, port);
        pbuf_free (b);
        flow_touch (self);
    }
}

static void
task_entry (void *data)
{
    const uint64_t timeout = hev_config_get_misc_udp_read_write_timeout ();
    const struct timespec poll = { 0 };

    hev_task_add_fd (task, kq, POLLIN);

    while (READ_ONCE (running)) {
        struct kevent events[EVENT_BATCH];
        uint64_t now, wait = 0;
        Flow *first;
        int i, n;

        /*
         * Held for the whole batch: an event points to its flow, and a new
         * flow could free that one meanwhile.
         */
        hev_task_mutex_lock (mutex);
        n = kevent (kq, NULL, 0, events, EVENT_BATCH, &poll);
        for (i = 0; i < n; i++)
            flow_receive (events[i].udata);

        now = now_ms ();
        while ((first = flow_first ())) {
            if (now < first->active + timeout) {
                wait = first->active + timeout - now;
                break;
            }
            flow_free (first);
        }
        hev_task_mutex_unlock (mutex);

        if (n > 0)
            hev_task_yield (HEV_TASK_YIELD);
        else if (wait)
            hev_task_sleep (wait);
        else
            hev_task_yield (HEV_TASK_WAITIO);
    }

    hev_task_mutex_lock (mutex);
    while (flow_first ())
        flow_free (flow_first ());
    hev_task_mutex_unlock (mutex);

    hev_task_del_fd (task, kq);
}

int
hev_udp_direct_init (int mode_, HevTaskMutex *mutex_)
{
    mode = mode_;
    mutex = mutex_;
    if (mode != HEV_UDP_DIRECT_ON)
        return 0;

    buffer = hev_malloc (DATAGRAM_MAX);
    kq = kqueue ();
    task = hev_task_new (-1);
    if (!buffer || (kq < 0) || !task) {
        LOG_E ("udp direct init");
        return -1;
    }
    hev_task_set_priority (task, 1);
    fcntl (kq, F_SETFD, FD_CLOEXEC);

    return 0;
}

void
hev_udp_direct_fini (void)
{
    if (task)
        hev_task_unref (task);
    if (kq >= 0)
        close (kq);
    if (buffer)
        hev_free (buffer);
    task = NULL;
    kq = -1;
    buffer = NULL;
    mode = 0;
}

void
hev_udp_direct_run (void)
{
    if (!task)
        return;

    WRITE_ONCE (running, 1);
    hev_task_run (hev_task_ref (task), task_entry, NULL);
}

void
hev_udp_direct_stop (void)
{
    if (!task)
        return;

    WRITE_ONCE (running, 0);
    hev_task_wakeup (task);
}

EXPORT_SYMBOL void
hev_socks5_tunnel_udp_reset (void)
{
    atomic_fetch_add (&generation, 1);
}

int
hev_udp_direct_count (void)
{
    return READ_ONCE (flow_count);
}

#endif /* __APPLE__ */
