/* Inert definitions of the board-probe symbols the diagnostic kit references.
 *
 * BootProgress.c reaches two hardware kits as weak imports: it mirrors every
 * console character to a CDC-ACM USB console (the shared layer's kit) and, at level 2,
 * prints the USB bring-up and SDCC1 eMMC counters. Neither applies here:
 * RMX1971 stores on UFS, so there is no SDCC1 driver to report from, and the
 * USB console is a bring-up device this port has not got to yet.
 *
 * They cannot simply be left out. A missing weak data symbol resolves to
 * address zero and the panel reads it, and boot_progress_putc() calls
 * rmx1971_usb_log_char() on the first character the kernel prints, so an
 * unresolved import is an immediate panic before anything is visible. Defining
 * them here keeps the diagnostic build intact and inert, which is what the
 * first boot on a new board wants: no poking at registers nobody has mapped.
 *
 * Replace each with the real thing when it exists -- a UFS log writer for this
 * board, or a USB console once DWC3 is up.
 */

typedef unsigned int u32;

volatile u32 rmx1971_usb_step;
volatile u32 rmx1971_usb_gcc;
volatile u32 rmx1971_usb_smmu;
volatile u32 rmx1971_usb_dwc;
volatile u32 rmx1971_usb_dsts;
volatile u32 rmx1971_usb_clk;
volatile u32 rmx1971_usb_pll;

/* Gating state as single digits. An eight digit hex word photographed off the
 * panel loses digits to OCR (00000001 came back as 000000001), and a wrong
 * digit on a status bit is worse than no digit at all, so these five are
 * published as 0 or 1: pwr = CFG_GDSCR PWR_ON, up = POWER_UP_COMPLETE,
 * mst/axi/utmi = that branch's CLK_OFF cleared. */
volatile u32 rmx1971_usb_pwr;
volatile u32 rmx1971_usb_up;
volatile u32 rmx1971_usb_mst;
volatile u32 rmx1971_usb_axi;
volatile u32 rmx1971_usb_utmi;

/* The same five slots for the controller itself once it can be read: GSNPSID,
 * GCTL, DSTS, GEVNTCOUNT, DCTL. A Synopsys id of 0x5533xxxx is the one reading
 * that proves the block is clocked and answering. */
volatile u32 rmx1971_usb_id;
volatile u32 rmx1971_usb_ctl;
volatile u32 rmx1971_usb_evt;
volatile u32 rmx1971_usb_dctl;

/* The three steps that have to happen in order for anything to enumerate:
 * id = GSNPSID looks like a DWC3, rst = the device soft reset cleared on its
 * own, run = RUN_STOP asserted and DSTS no longer reports DevCtrlHlt. */
volatile u32 rmx1971_usb_okid;
volatile u32 rmx1971_usb_okrst;
volatile u32 rmx1971_usb_okrun;

/* Which endpoint command stopped the bring-up, and the status nibble the core
 * returned for it: ep is (physical endpoint * 16 + command), so 9 is
 * DEPSTARTCFG on ep0 and 17 is SETEPCONFIG on ep0, 33 is the IN side. A
 * status of 15 means the command never cleared CMDACT. */
volatile u32 rmx1971_usb_ep;
volatile u32 rmx1971_usb_epst;
volatile u32 rmx1971_usb_phy;
/* Console path: pm = pump iterations (is the thread alive), lg = ring content in
 * 8 KiB units (has the console text ever been written), tx = transfers the core
 * accepted, cm = completions that came back, ts = the last of those status
 * nibbles. A host that sees nothing cannot tell these apart, which is the point
 * of putting them on the panel. */
volatile u32 rmx1971_usb_tx;
volatile u32 rmx1971_usb_cm;
volatile u32 rmx1971_usb_ts;
volatile u32 rmx1971_usb_lg;
volatile u32 rmx1971_usb_pm;
/* GTXFIFOSIZ 0..2 as found at probe time. FIFO 0 feeds EP0 and demonstrably works;
 * FIFO 1 and 2 belong to bulk IN and the notification endpoint and were never
 * programmed, so their depth is the question. */
volatile u32 rmx1971_usb_f0;
volatile u32 rmx1971_usb_f1;
volatile u32 rmx1971_usb_f2;
/* 0 = FIFO 1 already had RAM and was left alone, 1 = allocated, 2 = refused
 * because it would not fit in RAM1. */
volatile u32 rmx1971_usb_fa;
/* DTR as last reported by SET_CONTROL_LINE_STATE: 1 means a host has the port open. */
volatile u32 rmx1971_usb_dt;

/*
 * rmx1971_usb_log_char() used to be a stub here. It is now real: bsd/dev/sweet_log.c
 * appends every console character to a ring that the CDC-ECM gadget in
 * bsd/dev/sweet_usb.c drains over UDP, so defining it here as well would collide.
 */

void rmx1971_usb_poll(void)
{
}

volatile unsigned int rmx1971_emmc_step;
volatile unsigned int rmx1971_emmc_version;
volatile unsigned int rmx1971_emmc_caps;
volatile unsigned int rmx1971_emmc_state;
volatile unsigned int rmx1971_emmc_clock;
volatile unsigned int rmx1971_emmc_power;
volatile unsigned int rmx1971_emmc_halts;
