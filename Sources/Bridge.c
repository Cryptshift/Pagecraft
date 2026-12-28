#include "Bridge.h"
#include <arpa/inet.h>
#include <libimobiledevice/installation_proxy.h>
#include <libimobiledevice/sbservices.h>
#include <libimobiledevice/service.h>
#include <stdlib.h>
#include <string.h>

struct Connection {
  idevice_t device;
  lockdownd_client_t lock;
  service_client_t channel;
  sbservices_client_t art;
  char *identity[4];
  int sent;
};

void pc_close(Connection *c) {
  if (!c)
    return;
  if (c->art)
    sbservices_client_free(c->art);
  if (c->channel)
    service_client_free(c->channel);
  if (c->lock)
    lockdownd_client_free(c->lock);
  if (c->device)
    idevice_free(c->device);
  for (int i = 0; i < 4; i++)
    free(c->identity[i]);
  free(c);
}

Connection *pc_open(void) {
  Connection *c = calloc(1, sizeof(*c));
  char **ids = NULL;
  int count = 0;
  const char *keys[] = {NULL, "ProductType", "ProductVersion", "BuildVersion"};
  if (!c || idevice_get_device_list(&ids, &count) || count != 1 ||
      idevice_new(&c->device, ids[0]) ||
      lockdownd_client_new_with_handshake(c->device, &c->lock, "Pagecraft") ||
      lockdownd_get_device_udid(c->lock, &c->identity[0]) || !c->identity[0] ||
      strcmp(c->identity[0], ids[0]))
    goto fail;
  for (int i = 1; i < 4; i++) {
    plist_t value = NULL;
    if (lockdownd_get_value(c->lock, NULL, keys[i], &value) || !value)
      goto fail;
    plist_get_string_val(value, &c->identity[i]);
    plist_free(value);
    if (!c->identity[i] || !*c->identity[i])
      goto fail;
  }
  if (strncmp(c->identity[1], "iPhone", 6))
    goto fail;
  idevice_device_list_free(ids);
  return c;
fail:
  if (ids)
    idevice_device_list_free(ids);
  pc_close(c);
  return NULL;
}
const char *pc_identity(Connection *c, int i) {
  return i >= 0 && i < 4 ? c->identity[i] : NULL;
}

int pc_inventory(Connection *c, char **out, uint32_t *size) {
  instproxy_client_t client = NULL;
  plist_t result = NULL, opts = instproxy_client_options_new();
  int rc = -1;
  if (!opts)
    return rc;
  instproxy_client_options_add(opts, "ApplicationType", "Any", NULL);
  instproxy_client_options_set_return_attributes(opts, "ApplicationType",
                                                 "CFBundleIdentifier", NULL);
  lockdownd_service_descriptor_t desc = NULL;
  if (!lockdownd_start_service(c->lock, INSTPROXY_SERVICE_NAME, &desc) &&
      desc && !instproxy_client_new(c->device, desc, &client) &&
      !instproxy_browse(client, opts, &result) && result)
    rc = plist_to_bin(result, out, size);
  if (client)
    instproxy_client_free(client);
  if (desc)
    lockdownd_service_descriptor_free(desc);
  if (result)
    plist_free(result);
  plist_free(opts);
  return rc;
}
#define LIMIT (32u * 1024u * 1024u)
static int packet(Connection *c, const char *data, uint32_t size) {
  if (!size || size > LIMIT || !data)
    return -1;
  uint32_t header = htonl(size), sent = 0;
  char *buf = malloc(size + 4);
  if (!buf)
    return -1;
  memcpy(buf, &header, 4);
  memcpy(buf + 4, data, size);
  int rc = service_send(c->channel, buf, size + 4, &sent);
  free(buf);
  return rc || sent != size + 4 ? -1 : 0;
}
static int receive(Connection *c, char *buf, uint32_t size) {
  while (size) {
    uint32_t n = 0;
    if (service_receive_with_timeout(c->channel, buf, size, &n, 15000) || !n ||
        n > size)
      return -1;
    buf += n;
    size -= n;
  }
  return 0;
}
int pc_read(Connection *c, char **out, uint32_t *size) {
  lockdownd_service_descriptor_t desc = NULL;
  if (c->channel ||
      lockdownd_start_service(c->lock, SBSERVICES_SERVICE_NAME, &desc) || !desc)
    return -1;
  int rc = service_client_new(c->device, desc, &c->channel);
  lockdownd_service_descriptor_free(desc);
  if (rc)
    return -1;
  static const char query[] =
      "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict>"
      "<key>command</key><string>getIconState</string>"
      "<key>formatVersion</key><string>2</string></dict></plist>";
  uint32_t header;
  if (packet(c, query, sizeof(query) - 1) || receive(c, (char *)&header, 4))
    return -1;
  *size = ntohl(header);
  if (!*size || *size > LIMIT)
    return -1;
  *out = malloc(*size);
  return *out ? receive(c, *out, *size) : -1;
}
int pc_send(Connection *c, const char *data, uint32_t size) {
  if (!c->channel || c->sent)
    return -1;
  c->sent = 1;
  return packet(c, data, size);
}
char *pc_icon(Connection *c, const char *id, uint64_t *size) {
  if (!c->art &&
      sbservices_client_start_service(c->device, &c->art, "Pagecraft"))
    return NULL;
  char *data = NULL;
  if (sbservices_get_icon_pngdata(c->art, id, &data, size)) {
    free(data);
    return NULL;
  }
  return data;
}
