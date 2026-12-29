/*
 ============================================================================
 Name        : hev-udp-direct.h
 Description : UDP straight to the network, without the socks5 server.
               Added for ZapretiOS, see CHANGES-ZAPRETIOS.md.
 ============================================================================
 */

#ifndef __HEV_UDP_DIRECT_H__
#define __HEV_UDP_DIRECT_H__

#include <lwip/udp.h>

#include <hev-task-mutex.h>

/* socks5.udp in the config: 'direct' or 'off'. Zero leaves UDP to socks5. */
enum
{
    HEV_UDP_DIRECT_ON = 1,
    HEV_UDP_DIRECT_OFF = 2,
};

int hev_udp_direct_init (int mode, HevTaskMutex *mutex);
void hev_udp_direct_fini (void);

/* Runs the relay's task. It ends after hev_udp_direct_stop(). */
void hev_udp_direct_run (void);
void hev_udp_direct_stop (void);

/* Takes over a pcb that lwIP has just made for a new source address and port. */
void hev_udp_direct_accept (struct udp_pcb *pcb, const ip_addr_t *dest,
                            u16_t dest_port);

/*
 * The network changed: every flow opens a new socket for its next datagram.
 * May be called from any thread, at any time.
 */
void hev_socks5_tunnel_udp_reset (void);

/* How many flows are open now. */
int hev_udp_direct_count (void);

#endif /* __HEV_UDP_DIRECT_H__ */
