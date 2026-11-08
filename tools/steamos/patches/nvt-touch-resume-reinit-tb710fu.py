#!/usr/bin/env python3
"""TB710FU: Novatek NT36532 touch — recover after resume / DSI reset.

Symptoms (see docs/34-touch-resume-fix-ja.md):
  * after every s2idle resume the touchscreen stops working; the FW health
    poll reports "touch FW dead" and `nvt_update_firmware()` fails forever
    (`nvt_check_fw_reset_state failed (-1)`), so touch stays dead until a
    reboot;
  * `modprobe -r nvt_36xxx` oopses in `dpm_sysfs_remove()` because the driver
    hand-rolls its "novatek_ts" platform_device instead of allocating it with
    platform_device_alloc().

Fix:
  1. nvt_hw_reinit_locked(): RESX low->high pulse + chip-id re-detect +
     FW-info read.  This is what probe() does and the only thing that brings
     the die back after the panel/DSI power sequencing wedged its SPI
     interface.  The plain FW download only ever worked from a live
     bootloader, which is exactly what is missing after resume.
  2. The FW health work uses that helper instead of a bare FW download and
     skips the SPI when the system is suspended.
  3. The health poll runs every 2 s, so touch is usable again within ~2 s of
     an s2idle resume.  .resume deliberately does not touch the bus: the dpm
     resume phase runs with workqueues frozen and before userspace is thawed,
     so queueing work there is dropped and request_firmware() would deadlock.
  4. rmmod/shutdown no longer unregister the fake platform device (unloading
     is a recovery-only path; unregistering it crashes).

Apply in the kernel tree, then rebuild the driver module:
    python3 nvt-touch-resume-reinit-tb710fu.py
    make -s LOCALVERSION= -j"$(nproc)" modules
    # install drivers/input/touchscreen/NT36XXX_SPI/nvt_36xxx.ko on the rootfs
"""
import sys

P = "drivers/input/touchscreen/NT36XXX_SPI/nt36xxx.c"
s = open(P).read()


def sub(old, new, what, marker):
    """Replace `old` with `new` once; skip when `marker` is already there."""
    global s
    if marker in s:
        print("skip (already patched):", what)
        return
    if old not in s:
        sys.exit("anchor not found: %s" % what)
    s = s.replace(old, new, 1)


# --- 1) forward declaration ------------------------------------------------
sub(
    "/* TB710FU: the DSI host's boot-window error handling (dsi_err_worker ->",
    """/* TB710FU: after s2idle resume (and after the DSI host's own soft reset in
 * the boot window) the NT36532 die can end up with a wedged SPI interface:
 * the bootloader handshake never completes, so downloading the firmware from
 * that state fails forever and touch stays dead.  Only a RESX pulse plus a
 * chip-id re-detect (what probe does) revives the part. */
static int32_t nvt_ts_check_chip_ver_trim_loop(void);

/* TB710FU: the DSI host's boot-window error handling (dsi_err_worker ->""",
    "forward declaration",
    "nvt_ts_check_chip_ver_trim_loop(void);",
)

# --- 2) re-init helper + health work --------------------------------------
sub(
    """static void nvt_fw_health_work(struct work_struct *work)
{
	if (nvt_fw_alive_probe()) {
		NVT_ERR(\"fw health: touch FW dead, re-flashing\\n\");
		mutex_lock(&ts->lock);
		nvt_update_firmware(BOOT_UPDATE_FIRMWARE_NAME);
		mutex_unlock(&ts->lock);
		nvt_irq_enable(true);
	}
	queue_delayed_work(system_wq, &nvt_fw_health_dwork,
			   msecs_to_jiffies(5000));
}""",
    """/* TB710FU: RESX pulse + chip-id re-detect + FW-info read.  Must be called
 * with ts->lock held and the irq disabled.  The FW itself is not downloaded
 * here: after a reset the chip sits in its bootloader, so the caller falls
 * back to nvt_update_firmware() when the FW info block stays broken. */
static int nvt_hw_reinit_locked(bool *fw_broken)
{
	int32_t ret;

	*fw_broken = false;
	NVT_LOG(\"hw reinit: resetting TP\\n\");
	if (ts->reset_desc) {
		gpiod_set_value(ts->reset_desc, 0);
		msleep(20);
		gpiod_set_value(ts->reset_desc, 1);
		msleep(10);
	}

	ret = nvt_ts_check_chip_ver_trim_loop();
	if (ret) {
		/* The die is not answering at all (e.g. its rail is still off
		 * while the panel is down).  ts->mmap is NULL now, so no FW
		 * download may be attempted - just retry on the next tick. */
		NVT_ERR(\"hw reinit: chip is not identified\\n\");
		return ret;
	}
	if (nvt_get_fw_info()) {
		/* Chip answers but runs no firmware: a download will recover it. */
		NVT_ERR(\"hw reinit: FW info broken after reset\\n\");
		*fw_broken = true;
		return -1;
	}
	NVT_LOG(\"hw reinit: touch FW alive (fw_ver=0x%02X)\\n\", ts->fw_ver);
	return 0;
}

/* TB710FU: one recovery attempt; returns 0 when the FW answers afterwards. */
static int nvt_fw_recover(void)
{
	bool fw_broken = false;
	int ret;

	nvt_irq_enable(false);
	mutex_lock(&ts->lock);
	ret = nvt_hw_reinit_locked(&fw_broken);
	/* TB710FU: nvt_update_firmware() dereferences ts->mmap, which
	 * nvt_ts_check_chip_ver_trim_loop() sets to NULL when the chip does not
	 * answer.  Downloading then oopses in kworker (seen on 2026-11-08) and
	 * leaves system_wq wedged, so only download when the die was identified
	 * (FW info broken) - otherwise just retry on the next poll. */
	if (ret && fw_broken && ts->mmap)
		ret = nvt_update_firmware(BOOT_UPDATE_FIRMWARE_NAME);
	mutex_unlock(&ts->lock);
	nvt_irq_enable(true);

	return ret;
}

static void nvt_fw_health_work(struct work_struct *work)
{
	/* Never touch SPI while the system is suspended. */
	if (!ts->dev_pm_suspend) {
		/* A failed chip-id probe leaves ts->mmap NULL, and both
		 * nvt_fw_alive_probe() and nvt_get_fw_info() dereference it, so
		 * only probe when the map is valid and go straight to the
		 * re-init otherwise. */
		if (ts->mmap && !nvt_fw_alive_probe())
			goto poll;
		NVT_ERR(\"fw health: touch FW dead, re-initialising\\n\");
		nvt_fw_recover();
	}
poll:
	/* TB710FU: 2 s instead of 5 s so a resume-triggered FW wedge is
	 * repaired within a couple of seconds. */
	queue_delayed_work(system_wq, &nvt_fw_health_dwork,
			   msecs_to_jiffies(2000));
}""",
    "fw health work",
    "nvt_fw_recover(void)",
)

# --- 3) do not unregister the hand-rolled platform device on unload -------
sub(
    """static void nvt_ts_remove(struct spi_device *client)
{
	NVT_LOG(\"Removing driver...\\n\");

#if IS_ENABLED(NVT_PLATFORM_DRIVER)
	platform_device_unregister(nvt_ts_pdev);
#endif""",
    """static void nvt_ts_remove(struct spi_device *client)
{
	NVT_LOG(\"Removing driver...\\n\");

#if IS_ENABLED(NVT_PLATFORM_DRIVER)
	/* TB710FU: do NOT platform_device_unregister(nvt_ts_pdev) here.  The
	 * device is hand-rolled (kzalloc + platform_device_register()) so the
	 * driver core cannot tear it down and device_del() oopses in
	 * dpm_sysfs_remove() -> sysfs_unmerge_group() with a NULL kobj->sd. */
#endif""",
    "remove pdev top",
    "kobj->sd",
)

sub(
    """	cancel_delayed_work_sync(&nvt_fw_health_dwork);

#if IS_ENABLED(NVT_PLATFORM_DRIVER)
	platform_device_unregister(nvt_ts_pdev);
#endif""",
    """	cancel_delayed_work_sync(&nvt_fw_health_dwork);

#if IS_ENABLED(NVT_PLATFORM_DRIVER)
	/* TB710FU: see the top of this function - unregistering the hand-rolled
	 * platform_device crashes, so leave it alone. */
#endif""",
    "remove pdev",
    "see the top of this function - unregistering",
)

sub(
    """static void nvt_ts_shutdown(struct spi_device *client)
{
	NVT_LOG(\"Shutdown driver...\\n\");

	nvt_irq_enable(false);

#if IS_ENABLED(NVT_PLATFORM_DRIVER)
	platform_device_unregister(nvt_ts_pdev);
#endif""",
    """static void nvt_ts_shutdown(struct spi_device *client)
{
	NVT_LOG(\"Shutdown driver...\\n\");

	nvt_irq_enable(false);

#if IS_ENABLED(NVT_PLATFORM_DRIVER)
	/* TB710FU: see nvt_ts_remove() - unregistering the hand-rolled
	 * platform_device crashes, and on shutdown it gains nothing. */
#endif""",
    "shutdown pdev",
    "shutdown it gains nothing",
)

# --- 3) nvt_fw_alive_probe() must not dereference a NULL map --------------
sub(
    """static int nvt_fw_alive_probe(void)
{
	uint8_t buf[4] = { 0 };
	int i;

	usleep_range(20000, 20000);""",
    """static int nvt_fw_alive_probe(void)
{
	uint8_t buf[4] = { 0 };
	int i;

	/* TB710FU: nvt_ts_check_chip_ver_trim_loop() sets ts->mmap to NULL when
	 * the die does not answer; reading EVENT_BUF_ADDR through it oopses. */
	if (!ts->mmap)
		return -1;

	usleep_range(20000, 20000);""",
    "probe mmap guard",
    "die does not answer; reading EVENT_BUF_ADDR",
)

open(P, "w").write(s)
print("patched", P)
