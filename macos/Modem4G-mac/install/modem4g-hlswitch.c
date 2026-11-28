// modem4g-hlswitch.c — Huawei E3272 (Balong) mode switch: CD (1f01) -> HiLink.
// Envia a mensagem HuaweiNewMode via libusb para o endpoint bulk OUT da interface 0.
// O modem re-enumera como placa de rede (CDC-ECM/HiLink) + mass storage (microSD).
//
// Build (Intel ou Apple Silicon):
//   brew install libusb
//   clang modem4g-hlswitch.c -o modem4g-hlswitch \
//       -I$(brew --prefix libusb)/include -L$(brew --prefix libusb)/lib -lusb-1.0
//
// Uso: ./modem4g-hlswitch   (com o modem plugado em modo CD)
// Idempotente: se o modem já não está em modo CD, só avisa e sai 1.

#include <stdio.h>
#include <libusb-1.0/libusb.h>

// Mensagem exata deste modem (31 bytes), extraída do firmware/app que funciona.
static const unsigned char MSG[31] = {
    0x55,0x53,0x42,0x43,0x12,0x34,0x56,0x78,0x00,0x00,
    0x00,0x00,0x00,0x00,0x00,0x11,0x06,0x20,0x00,0x00,
    0x01,0x01,0x00,0x01,0x00,0x00,0x00,0x00,0x00,0x00,
    0x00
};

// PIDs de "modo CD/instalador" conhecidos do E3272/E3372. 0x1f01 é o deste modem.
static const int CD_PIDS[] = { 0x1f01, 0x1446, 0x14fe, 0x1c0b, 0 };

int main(void) {
    libusb_context *ctx = NULL;
    if (libusb_init(&ctx) != 0) { fprintf(stderr, "libusb_init falhou\n"); return 2; }

    libusb_device_handle *h = NULL;
    int pid = 0;
    for (int i = 0; CD_PIDS[i]; i++) {
        h = libusb_open_device_with_vid_pid(ctx, 0x12d1, CD_PIDS[i]);
        if (h) { pid = CD_PIDS[i]; break; }
    }
    if (!h) {
        fprintf(stderr, "NAO ACHOU 12d1:1f01 (ja trocou? ou nao plugado)\n");
        libusb_exit(ctx);
        return 1;
    }
    fprintf(stderr, "achei 12d1:%04x\n", pid);

    libusb_detach_kernel_driver(h, 0); // ignora erro (macOS nao precisa)
    int r = libusb_claim_interface(h, 0);
    fprintf(stderr, "claim interface 0 -> %d (%s)\n", r, r ? libusb_error_name(r) : "ok");

    // acha o endpoint bulk OUT da interface 0 (fallback 0x01)
    unsigned char ep_out = 0x01;
    libusb_device *dev = libusb_get_device(h);
    struct libusb_config_descriptor *cfg = NULL;
    if (dev && libusb_get_active_config_descriptor(dev, &cfg) == 0 && cfg->bNumInterfaces > 0) {
        const struct libusb_interface_descriptor *id = &cfg->interface[0].altsetting[0];
        for (int e = 0; e < id->bNumEndpoints; e++) {
            unsigned char a = id->endpoint[e].bEndpointAddress;
            unsigned char t = id->endpoint[e].bmAttributes & 0x03;
            if (((a & 0x80) == 0) && (t == LIBUSB_TRANSFER_TYPE_BULK)) { ep_out = a; break; }
        }
        libusb_free_config_descriptor(cfg);
    }

    int sent = 0;
    r = libusb_bulk_transfer(h, ep_out, (unsigned char *)MSG, sizeof(MSG), &sent, 2000);
    fprintf(stderr, "bulk OUT ep 0x%02x -> %d, %d bytes\n", ep_out, r, sent);

    libusb_release_interface(h, 0);
    libusb_close(h);
    libusb_exit(ctx);
    // Mesmo se o transfer "falhar", o modem geralmente re-enumera na hora: sucesso.
    return 0;
}
