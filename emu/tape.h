#ifndef TAPE_H
#define TAPE_H

#include "machine.h"
#include "terminal.h"

/* tape_mount() - Initialize tape reader with dual-mode support:
 *   - Accepts a file path (existing behavior) OR
 *   - Initializes terminal I/O when no path is provided (NULL/empty string)
 * Returns: 0 on success, -1 on error
 */
int tape_mount(const char *path);

/* tape_status() - Return tape status bits:
 *   bit 0 = byte ready under read head
 *   bit 1 = end of tape (or terminal EOF)
 * Returns: status byte with appropriate bits set
 */
uint8_t tape_status(void);

/* tape_read() - Read next character from tape or terminal:
 *   - From file: returns next byte, sets EOF when end reached
 *   - From terminal: uses terminal_read(), handles ASCII conversion
 *   Returns: uint8_t byte value, 0x1A (Ctrl-Z) for CP/M-style EOF
 */
uint8_t tape_read(void);

/* tape_unmount() - release the tape (file buffer or terminal) */
void tape_unmount(void);

/* tape_mount_mem() - mount a tape held in memory (the data is copied) */
int tape_mount_mem(const void *data, size_t len);

#endif /* TAPE_H */
