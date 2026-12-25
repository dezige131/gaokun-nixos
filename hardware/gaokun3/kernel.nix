{
  lib,
  pkgs,
  ...
}:

let
  fw = pkgs.gaokun3-firmware;
in
{
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_gaokun3;

  # Cold-boot initramfs drivers matching gaokun3/packages dracut 90-gaokun3.conf.
  # Disable x86/generic default modules (e.g. ahci, hid-sensor-hub from iio.nix)
  # that are absent in gaokun3_defconfig.
  boot.initrd.includeDefaultModules = false;
  boot.initrd.availableKernelModules = lib.mkForce [
    "nvme"
    "ext4"
    "vfat"
    "nls_cp437"
    "nls_iso8859_1"
    "dm_mod"
    "sd_mod"
    "usbhid"
    "hid_generic"
    "xhci_hcd"
    "dwc3"
    "i2c_qcom_geni"
    "gpi"
    "phy_qcom_qmp_pcie"
    "phy_qcom_qmp_combo"
    "phy_qcom_qmp_usb"
    "phy_qcom_snps_femto_v2"
    "gpio_sbu_mux"
    "usb_storage"
    "uas"
    "qcom_q6v5_pas"
    "qcom_q6v5_adsp"
    "qcom_glink_smem"
    "pmic_glink"
    "pmic_glink_altmode"
    "qrtr"
    "qrtr_smd"
    "gpucc_sc8280xp"
    "dispcc_sc8280xp"
    "icc_osm_l3"
    "nvmem_qcom_spmi_sdam"
    "i2c_hid_of"
    "hid_multitouch"
  ];
  boot.initrd.kernelModules = [
    "i2c_qcom_geni"
    "gpi"
    "phy_qcom_snps_femto_v2"
    "gpio_sbu_mux"
    "qrtr"
    "qrtr_smd"
    "gpucc_sc8280xp"
    "dispcc_sc8280xp"
    "icc_osm_l3"
    "nvmem_qcom_spmi_sdam"
    "qcom_q6v5_pas"
    "qcom_q6v5_adsp"
    "qcom_glink_smem"
    "pmic_glink"
    "pmic_glink_altmode"
  ];

  # Stage-2 hardware modules matching gaokun3/packages modules-load.d/*.conf
  boot.kernelModules = [
    # Display & touchscreen
    "panel_himax_hx83121a"
    "himax_hx83121a_spi"
    "msm"
    "hid_multitouch"
    # Audio
    "lpasscc_sc8280xp"
    "snd_q6apm"
    "q6prm"
    "snd_soc_sc8280xp"
    # Wi-Fi & Bluetooth
    "pci_pwrctrl_pwrseq"
    "ath11k_pci"
    "btqca"
    "uhid"
    # Sensors & Protection Domain mapper (SLPI/SDSP FastRPC + in-kernel QCOM PD mapper)
    "qcom_pd_mapper"
    "fastrpc"
    # BBRv3 + KVM host modules
    "tcp_bbr3"
    "vhost_net"
    "vhost_vsock"
    "tun"
  ];

  # Base board kernel parameters for EL2/KVM mode:
  # NOTE: arm64.nopauth is intentionally OMITTED in EL2 so hardware Pointer
  # Authentication (PAC) stays enabled. The EL1 fallback specialisation adds
  # arm64.nopauth back.
  boot.kernelParams = [
    "clk_ignore_unused"
    "pd_ignore_unused"
    "deferred_probe_timeout=60"
    "pcie_aspm.policy=powersupersave"
    "efi=noruntime"
    "fbcon=rotate:1"
    # Huawei 12d1:10b8 keyboard/touchpad/pen-pressure MCU:
    # 0x20000000 (HID_QUIRK_NO_INIT_REPORTS) | 0x01000000 (HID_QUIRK_IDLE_ON_RESUME,
    # gaokun3/linux dev commit 0ef6620 so pen pressure interface 0 resumes cleanly).
    "usbhid.quirks=0x12d1:0x10b8:0x21000000"
    "qcom_qseecom_fpcmd.fp_img_path=${fw}/lib/firmware/fingerpr.mbn"
    "qcom_qseecom_fpcmd.gdx_cfg_path=${fw}/lib/firmware/gaokun3-goodix-cfg.bin"
    "systemd.restore_state=0"
    "loglevel=4"
  ];
}
