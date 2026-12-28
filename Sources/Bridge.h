#include <stdint.h>
typedef struct Connection Connection;
Connection *pc_open(void);
void pc_close(Connection *);
const char *pc_identity(Connection *, int);
int pc_inventory(Connection *, char **, uint32_t *);
int pc_read(Connection *, char **, uint32_t *);
int pc_send(Connection *, const char *, uint32_t);
char *pc_icon(Connection *, const char *, uint64_t *);
