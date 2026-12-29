// Checks "Calls and games (UDP)" on the Mac: runs hev-socks5-tunnel on a fake
// tunnel (a socket pair), plays the app's side with hand-made IP packets, and
// uses real sockets on localhost as the servers. See tools/check-udp.sh.
#include <arpa/inet.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <unistd.h>

int hev_socks5_tunnel_main_from_str(const unsigned char *config, unsigned int len, int tun_fd);
void hev_socks5_tunnel_quit(void);
void hev_socks5_tunnel_udp_reset(void);
int hev_udp_direct_count(void);

enum { MAX_FLOWS = 8, IDLE_MS = 1500, WAIT_MS = 2000, QUIET_MS = 150 };

static int tun = -1, failures = 0;

static void check(bool ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failures++;
}

// The servers run on localhost, which the engine refuses to reach. So the checks
// call them by documentation addresses, and check-udp.sh compiles the engine's
// sendto and recvfrom as the two functions below, which translate.
#define HOST4 "192.0.2.1"
#define HOST6 "2001:db8::1"

static void translate(struct sockaddr *a, const char *from4, const char *to4, const char *from6, const char *to6) {
    struct in6_addr from;
    void *addr = a->sa_family == AF_INET6 ? (void *)&((struct sockaddr_in6 *)a)->sin6_addr
                                          : (void *)&((struct sockaddr_in *)a)->sin_addr;
    inet_pton(a->sa_family, a->sa_family == AF_INET6 ? from6 : from4, &from);
    if (memcmp(addr, &from, a->sa_family == AF_INET6 ? 16 : 4)) return;
    inet_pton(a->sa_family, a->sa_family == AF_INET6 ? to6 : to4, addr);
}

ssize_t check_sendto(int fd, const void *data, size_t len, int flags, const struct sockaddr *to, socklen_t toLen) {
    struct sockaddr_storage real = {0};
    memcpy(&real, to, toLen);
    translate((struct sockaddr *)&real, HOST4, "127.0.0.1", HOST6, "::1");
    return sendto(fd, data, len, flags, (struct sockaddr *)&real, toLen);
}

ssize_t check_recvfrom(int fd, void *data, size_t len, int flags, struct sockaddr *from, socklen_t *fromLen) {
    ssize_t n = recvfrom(fd, data, len, flags, from, fromLen);
    if (n >= 0) translate(from, "127.0.0.1", HOST4, "::1", HOST6);
    return n;
}

// MARK: - The app's side of the tunnel

typedef struct {
    bool v6;
    uint8_t src[16], dst[16];
    uint8_t proto;          // 17 UDP, 1 ICMP, 58 ICMPv6, 6 TCP
    uint8_t body[65536];    // what follows the IP header
    int len;
    bool checksumOK;
} Packet;

static uint32_t add(uint32_t sum, const uint8_t *p, int len) {
    for (int i = 0; i + 1 < len; i += 2) sum += p[i] << 8 | p[i + 1];
    if (len & 1) sum += p[len - 1] << 8;
    return sum;
}

static uint16_t fold(uint32_t sum) {
    while (sum >> 16) sum = (sum & 0xffff) + (sum >> 16);
    return ~sum;
}

static uint16_t checksum(bool v6, const uint8_t *src, const uint8_t *dst, uint8_t proto, const uint8_t *body, int len) {
    uint32_t sum = 0;
    if (proto != 1) sum = add(add(proto + len, src, v6 ? 16 : 4), dst, v6 ? 16 : 4);
    return fold(add(sum, body, len));
}

static int address(const char *text, uint8_t *out) {
    return inet_pton(strchr(text, ':') ? AF_INET6 : AF_INET, text, out);
}

static void sendIP(bool v6, const uint8_t *src, const uint8_t *dst, uint8_t proto, const uint8_t *body, int len,
                   int fragment, bool more) {
    uint8_t out[4 + 40 + 2000] = {0};
    uint8_t *ip = out + 4;
    int hlen = v6 ? 40 : 20;
    uint32_t family = htonl(v6 ? AF_INET6 : AF_INET);
    memcpy(out, &family, 4);
    if (v6) {
        ip[0] = 0x60; ip[4] = len >> 8; ip[5] = len; ip[6] = proto; ip[7] = 64;
        memcpy(ip + 8, src, 16); memcpy(ip + 24, dst, 16);
    } else {
        int total = hlen + len, offset = fragment / 8 | (more ? 0x2000 : 0);
        ip[0] = 0x45; ip[2] = total >> 8; ip[3] = total; ip[5] = 7; ip[6] = offset >> 8; ip[7] = offset;
        ip[8] = 64; ip[9] = proto;
        memcpy(ip + 12, src, 4); memcpy(ip + 16, dst, 4);
        uint16_t sum = fold(add(0, ip, 20));
        ip[10] = sum >> 8; ip[11] = sum;
    }
    memcpy(ip + hlen, body, len);
    if (write(tun, out, 4 + hlen + len) < 0) perror("tunnel write");
}

static void appSend(int port, const char *to, int toPort, const void *data, int len) {
    uint8_t src[16], dst[16], udp[8 + 4000] = {0};
    bool v6 = strchr(to, ':');
    address(v6 ? "fd66:7a70:7265::1" : "198.18.0.1", src);
    address(to, dst);
    int n = 8 + len;
    udp[0] = port >> 8; udp[1] = port; udp[2] = toPort >> 8; udp[3] = toPort; udp[4] = n >> 8; udp[5] = n;
    memcpy(udp + 8, data, len);
    uint16_t sum = checksum(v6, src, dst, 17, udp, n);
    udp[6] = sum >> 8; udp[7] = sum;
    if (n <= 1400) { sendIP(v6, src, dst, 17, udp, n, 0, false); return; }
    for (int at = 0; at < n; at += 1400) // IPv4 fragments
        sendIP(false, src, dst, 17, udp + at, n - at < 1400 ? n - at : 1400, at, at + 1400 < n);
}

static bool appReceive(Packet *p, int timeout) {
    static uint8_t in[65536 + 64];
    struct pollfd wait = {.fd = tun, .events = POLLIN};
    if (poll(&wait, 1, timeout) <= 0) return false;
    ssize_t n = read(tun, in, sizeof in);
    if (n < 24) return false;
    uint8_t *ip = in + 4;
    p->v6 = ip[0] >> 4 == 6;
    int hlen = p->v6 ? 40 : (ip[0] & 15) * 4;
    p->proto = p->v6 ? ip[6] : ip[9];
    memcpy(p->src, ip + (p->v6 ? 8 : 12), p->v6 ? 16 : 4);
    memcpy(p->dst, ip + (p->v6 ? 24 : 16), p->v6 ? 16 : 4);
    p->len = (int)n - 4 - hlen;
    memcpy(p->body, ip + hlen, p->len);
    p->checksumOK = checksum(p->v6, p->src, p->dst, p->proto, p->body, p->len) == 0
        && (p->v6 || fold(add(0, ip, hlen)) == 0);
    return true;
}

// The app gets `data` on `port`, from `from`:`fromPort`.
static bool appGets(int port, const char *from, int fromPort, const void *data, int len) {
    static Packet p;
    uint8_t src[16];
    address(from, src);
    if (!appReceive(&p, WAIT_MS)) return false;
    return p.proto == 17 && p.checksumOK && p.len == 8 + len && !memcmp(p.src, src, p.v6 ? 16 : 4)
        && (p.body[0] << 8 | p.body[1]) == fromPort && (p.body[2] << 8 | p.body[3]) == port
        && !memcmp(p.body + 8, data, len);
}

// The app gets "port unreachable" from `from`, about its datagram port -> toPort.
static bool appGetsUnreachable(int port, const char *from, int toPort) {
    static Packet p;
    uint8_t src[16];
    address(from, src);
    if (!appReceive(&p, WAIT_MS)) return false;
    int inner = 8 + (p.v6 ? 40 : 20);
    bool kind = p.v6 ? p.proto == 58 && p.body[0] == 1 && p.body[1] == 4
                     : p.proto == 1 && p.body[0] == 3 && p.body[1] == 3;
    return kind && p.checksumOK && p.len >= inner + 8 && !memcmp(p.src, src, p.v6 ? 16 : 4)
        && (p.body[inner] << 8 | p.body[inner + 1]) == port && (p.body[inner + 2] << 8 | p.body[inner + 3]) == toPort;
}

static bool appGetsNothing(void) {
    static Packet p;
    return !appReceive(&p, QUIET_MS);
}

// The three packets that open a TCP connection.
static bool appConnects(int port, const char *to, int toPort) {
    static Packet p;
    uint8_t src[16], dst[16];
    uint8_t tcp[20] = {port >> 8, port, toPort >> 8, toPort, 0, 0, 0, 1, 0, 0, 0, 0, 0x50, 2, 0xff, 0xff};
    address("198.18.0.1", src); address(to, dst);
    for (int step = 0; step < 2; step++) {
        tcp[16] = tcp[17] = 0;
        uint16_t sum = checksum(false, src, dst, 6, tcp, 20);
        tcp[16] = sum >> 8; tcp[17] = sum;
        sendIP(false, src, dst, 6, tcp, 20, 0, false);
        if (step == 1) return true;
        if (!appReceive(&p, WAIT_MS) || p.proto != 6 || p.body[13] != 0x12) return false; // SYN ACK
        tcp[7] = 2; tcp[13] = 0x10;
        memcpy(tcp + 8, p.body + 4, 4);
        for (int i = 11; i >= 8 && ++tcp[i] == 0; i--) {} // their number plus one
    }
    return false;
}

// MARK: - Servers on localhost

typedef struct { int fd, port; } Server;
typedef struct { struct sockaddr_storage addr; socklen_t len; int port, bytes; uint8_t data[4000]; } Received;

static Server serve(bool v6, int type) {
    struct sockaddr_in6 a6 = {.sin6_len = sizeof a6, .sin6_family = AF_INET6, .sin6_addr = IN6ADDR_LOOPBACK_INIT};
    struct sockaddr_in a4 = {.sin_len = sizeof a4, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    struct sockaddr *a = v6 ? (struct sockaddr *)&a6 : (struct sockaddr *)&a4;
    socklen_t len = a->sa_len;
    Server s = {.fd = socket(a->sa_family, type, 0)};
    // The system picks a free high port.
    if (s.fd < 0 || bind(s.fd, a, len) != 0 || getsockname(s.fd, a, &len) != 0) { perror("server"); exit(2); }
    if (type == SOCK_STREAM) listen(s.fd, 4);
    s.port = ntohs(v6 ? a6.sin6_port : a4.sin_port);
    return s;
}

static bool serverGets(Server s, Received *r, int timeout) {
    struct pollfd wait = {.fd = s.fd, .events = POLLIN};
    if (poll(&wait, 1, timeout) <= 0) return false;
    r->len = sizeof r->addr;
    r->bytes = (int)recvfrom(s.fd, r->data, sizeof r->data, 0, (struct sockaddr *)&r->addr, &r->len);
    r->port = ntohs(((struct sockaddr_in *)&r->addr)->sin_port); // same place in sockaddr_in6
    return r->bytes >= 0;
}

static void reply(Server s, const Received *to, const void *data, int len) {
    if (sendto(s.fd, data, len, 0, (const struct sockaddr *)&to->addr, to->len) != len) perror("reply");
}

// One datagram there and one back; returns the port the server saw, or 0.
static int echo(int port, const char *host, Server s, const void *data, int len) {
    static Received r;
    appSend(port, host, s.port, data, len);
    if (!serverGets(s, &r, WAIT_MS) || r.bytes != len || memcmp(r.data, data, len)) return 0;
    reply(s, &r, data, len);
    return appGets(port, host, s.port, data, len) ? r.port : 0;
}

// MARK: - The engine

static char config[600];
static int hevEnd;

static void *runHev(void *unused) {
    int code = hev_socks5_tunnel_main_from_str((const uint8_t *)config, (unsigned)strlen(config), hevEnd);
    if (code != 0) { printf("FAIL hev exited with %d\n", code); exit(1); }
    return NULL;
}

static pthread_t start(const char *udp, int socksPort) {
    int pair[2], size = 1 << 20;
    if (socketpair(AF_UNIX, SOCK_DGRAM, 0, pair) != 0) { perror("socketpair"); exit(2); }
    for (int i = 0; i < 2; i++) {
        setsockopt(pair[i], SOL_SOCKET, SO_SNDBUF, &size, sizeof size);
        setsockopt(pair[i], SOL_SOCKET, SO_RCVBUF, &size, sizeof size);
    }
    tun = pair[0]; hevEnd = pair[1];
    snprintf(config, sizeof config,
             "tunnel:\n  mtu: 1500\nsocks5:\n  port: %d\n  address: 127.0.0.1\n  udp: '%s'\nmisc:\n"
             "  task-stack-size: 24576\n  log-level: warn\n  udp-read-write-timeout: %d\n  udp-direct-max-flows: %d\n",
             socksPort, udp, IDLE_MS, MAX_FLOWS);
    pthread_t thread;
    pthread_create(&thread, NULL, runHev, NULL);
    usleep(100000);
    return thread;
}

static void stop(pthread_t thread) {
    hev_socks5_tunnel_quit();
    pthread_join(thread, NULL);
    close(tun); close(hevEnd);
}

static int openFiles(void) {
    int count = 0;
    for (int fd = 0; fd < 1024; fd++) if (fcntl(fd, F_GETFD) >= 0) count++;
    return count;
}

static void refusals(const char *when) {
    char what[100];
    const int ports[] = {443, 80, 53};
    for (int i = 0; i < 3; i++) {
        appSend(41000 + i, "198.51.100.7", ports[i], "quic", 4);
        snprintf(what, sizeof what, "%s: IPv4 port %d is refused at once", when, ports[i]);
        check(appGetsUnreachable(41000 + i, "198.51.100.7", ports[i]), what);
        appSend(41000 + i, "2001:db8:5::7", ports[i], "quic", 4);
        snprintf(what, sizeof what, "%s: IPv6 port %d is refused at once", when, ports[i]);
        check(appGetsUnreachable(41000 + i, "2001:db8:5::7", ports[i]), what);
    }
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    static Received r, r2;
    static uint8_t big[3000];
    for (int i = 0; i < (int)sizeof big; i++) big[i] = i * 7;
    Server a = serve(false, SOCK_DGRAM), b = serve(false, SOCK_DGRAM), stranger = serve(false, SOCK_DGRAM);
    Server a6 = serve(true, SOCK_DGRAM), b6 = serve(true, SOCK_DGRAM), stranger6 = serve(true, SOCK_DGRAM);
    Server socks = serve(false, SOCK_STREAM);
    int before = openFiles();

    pthread_t t = start("direct", socks.port);

    // One local port, many peers.
    int p1 = echo(40001, HOST4, a, "one", 3), p2 = echo(40001, HOST4, b, "two", 3);
    check(p1 && p2, "IPv4: two peers answer one app port");
    check(p1 == p2, "IPv4: both peers see the same outside port");
    p1 = echo(40001, HOST6, a6, "one", 3); p2 = echo(40001, HOST6, b6, "two", 3);
    check(p1 && p2, "IPv6: two peers answer one app port");
    check(p1 == p2, "IPv6: both peers see the same outside port");
    check(hev_udp_direct_count() == 2, "one flow per app port and IP version");

    appSend(40001, HOST4, a.port, "hi", 2);
    check(serverGets(a, &r, WAIT_MS), "peer A gets it");
    reply(stranger, &r, "it's me", 7);
    check(appGets(40001, HOST4, stranger.port, "it's me", 7), "IPv4: a different peer's answer arrives, with its own address");
    appSend(40001, HOST6, a6.port, "hi", 2);
    check(serverGets(a6, &r, WAIT_MS), "peer A gets it");
    reply(stranger6, &r, "it's me", 7);
    check(appGets(40001, HOST6, stranger6.port, "it's me", 7), "IPv6: a different peer's answer arrives, with its own address");

    check(echo(40001, HOST4, a, "", 0), "an empty datagram goes both ways");
    check(echo(40001, HOST4, a, big, sizeof big), "a fragmented datagram goes both ways whole");

    // Refused ports, for new and for known app ports.
    refusals("new app port");
    check(hev_udp_direct_count() == 2, "refused ports open no flow");
    appSend(40001, "198.51.100.7", 443, "quic", 4);
    check(appGetsUnreachable(40001, "198.51.100.7", 443), "port 443 is refused from an app port already in use");
    check(echo(40001, HOST4, a, "still", 5), "and that app port keeps working");
    appSend(40009, "224.0.0.251", 5353, "mdns", 4);
    appSend(40009, "255.255.255.255", 9999, "all", 3);
    appSend(40009, "ff02::fb", 5353, "mdns", 4);
    check(appGetsNothing(), "multicast and broadcast are dropped without an answer");

    // The extension's own localhost services are not the app's business.
    appSend(40009, "127.0.0.1", a.port, "x", 1);
    appSend(40009, "127.0.0.2", a.port, "x", 1);
    appSend(40009, "::1", a6.port, "x", 1);
    check(!serverGets(a, &r, QUIET_MS) && !serverGets(a6, &r, QUIET_MS), "localhost is out of reach");
    static Packet ignored;
    while (appReceive(&ignored, QUIET_MS)) {}

    // A new network.
    p1 = echo(40001, HOST4, a, "before", 6);
    hev_socks5_tunnel_udp_reset();
    p2 = echo(40001, HOST4, a, "after", 5);
    check(p1 && p2 && p1 != p2, "after a network change the app port gets a new socket and works");

    // The cap: the busy call stays, the oldest of the others goes.
    bool all = true;
    for (int i = 0; i < 3 * MAX_FLOWS; i++) {
        all = echo(42000 + i, HOST4, b, "flood", 5) && all;
        all = echo(40001, HOST4, a, "call", 4) == p2 && all;
        all = hev_udp_direct_count() <= MAX_FLOWS && all;
    }
    check(all && hev_udp_direct_count() == MAX_FLOWS, "at the cap the oldest flow goes, the busy one keeps its socket");

    // A burst: a call sends 50 to 100 a second.
    int back = 0;
    for (int i = 0; i < 5000; i++) back += echo(40001, HOST4, a, big, 1200) == p2;
    check(back == 5000, "5000 datagrams there and back, none lost");
    for (int i = 0; i < 20; i++) { appSend(40001, HOST4, a.port, big, 1000); }
    back = 0;
    while (back < 20 && serverGets(a, &r2, WAIT_MS)) back++;
    for (int i = 0; i < back; i++) reply(a, &r2, big, 1000);
    int got = 0;
    while (got < back && appGets(40001, HOST4, a.port, big, 1000)) got++;
    check(got == 20, "20 at once arrive");

    // Idle.
    usleep((IDLE_MS - 700) * 1000);
    p1 = echo(40001, HOST4, a, "keep", 4);
    usleep(1000000);
    check(p1 == p2 && hev_udp_direct_count() == 1, "idle flows end, the active one stays");
    usleep((IDLE_MS - 600) * 1000);
    check(hev_udp_direct_count() == 0, "it ends too once it is idle");
    check(echo(40001, HOST4, a, "again", 5), "the app port works again after that");

    // TCP still goes to the SOCKS server, and UDP never did.
    struct pollfd incoming = {.fd = socks.fd, .events = POLLIN};
    check(poll(&incoming, 1, 0) == 0, "UDP never reached the SOCKS server");
    check(appConnects(43000, "198.51.100.7", 443) && poll(&incoming, 1, WAIT_MS) == 1, "TCP goes to the SOCKS server");

    // Stop with flows open, then run again with UDP off.
    stop(t);
    check(hev_udp_direct_count() == 0, "stopping ends every flow");
    t = start("off", socks.port);
    appSend(40001, HOST4, a.port, "off", 3);
    check(!serverGets(a, &r, QUIET_MS), "UDP off: nothing leaves");
    appSend(40002, "198.51.100.7", 50000, "off", 3);
    check(appGetsUnreachable(40001, HOST4, a.port) && appGetsUnreachable(40002, "198.51.100.7", 50000),
          "UDP off: refused at once");
    refusals("UDP off");
    stop(t);
    check(openFiles() == before, "no socket is left open");

    printf(failures ? "%d checks failed\n" : "all checks passed\n", failures);
    return failures != 0;
}
