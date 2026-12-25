# Three-tier power & thermal profile management for Huawei MateBook E Go (gaokun3 / SC8280XP).
#
# Replaces the no-op `power-profiles-daemon` placeholder driver on DT/ARM64 with
# TuneD + tuned-ppd (`org.freedesktop.UPower.PowerProfiles` / `net.hadess.PowerProfiles`),
# exposing native `power-saver`, `balanced`, and `performance` modes to Denial,
# KDE Plasma 6, and CLI tools, with automatic AC/battery switching via UPower.
#
# CPU frequency bounds, GPU floor/cap, and board thermistor (`sys-therm1..4`)
# passive thermal trip points mirror `gaokun3-dev/android_device_huawei_gaokun3`
# (`power/powerhint.json`, `power/README.md`, `thermal/Thermal.cpp`) and the
# stock Huawei MateBook E Go Windows ACPI DPTF tables:
#   - Set A (Balanced / Battery):      sys-therm1..4 = 54 / 58 / 58(GPU),65 / 64 °C
#   - Set B (Balanced / AC):           sys-therm1..4 = 54 / 58 / 57(GPU),70 / 63 °C
#   - Set C (Performance, WMI THMS):   sys-therm1..3 = 60 / 64 / (58|57)(GPU),68 / (64|63) °C
# Kernel die passive (85 °C) and critical (100/110 °C) safety trips remain untouched.
{
  pkgs,
  ...
}:

let
  applyProfileScript = pkgs.writeShellScript "gaokun3-apply-power-profile" ''
    set -eu
    export PATH="${pkgs.coreutils}/bin"

    profile="''${1:-}"
    action="''${2:-start}"
    extra="''${3:-}"

    write_sysfs() {
      local path="$1" val="$2"
      [ -w "$path" ] || return 0
      printf '%s\n' "$val" > "$path" 2>/dev/null || true
    }

    set_cpu_policy() {
      local dir="$1" want_min="$2" want_max="$3" rate_us="$4"
      [ -d "$dir" ] || return 0

      local hw_min hw_max target_max target_min
      hw_min="$(cat "$dir/cpuinfo_min_freq" 2>/dev/null || echo 0)"
      hw_max="$(cat "$dir/cpuinfo_max_freq" 2>/dev/null || echo 0)"
      [ "$hw_max" -gt 0 ] || return 0

      if [ "$want_max" = "max" ] || [ "$want_max" -gt "$hw_max" ]; then
        target_max="$hw_max"
      elif [ "$want_max" -lt "$hw_min" ]; then
        target_max="$hw_min"
      else
        target_max="$want_max"
      fi

      if [ "$want_min" = "min" ] || [ "$want_min" -lt "$hw_min" ]; then
        target_min="$hw_min"
      elif [ "$want_min" -gt "$target_max" ]; then
        target_min="$target_max"
      else
        target_min="$want_min"
      fi

      # Widen bounds before narrowing so min <= max always holds across transitions
      write_sysfs "$dir/scaling_min_freq" "$hw_min"
      write_sysfs "$dir/scaling_max_freq" "$hw_max"
      write_sysfs "$dir/scaling_governor" "schedutil"
      write_sysfs "$dir/schedutil/rate_limit_us" "$rate_us"
      write_sysfs "$dir/scaling_max_freq" "$target_max"
      write_sysfs "$dir/scaling_min_freq" "$target_min"
    }

    set_gpu_freq() {
      local dir="/sys/class/devfreq/3d00000.gpu"
      local want_min="$1" want_max="$2"
      [ -d "$dir" ] || return 0
      [ -r "$dir/available_frequencies" ] || return 0

      local -a freqs=()
      read -r -a freqs < "$dir/available_frequencies" || return 0
      [ "''${#freqs[@]}" -ge 1 ] || return 0

      local hw_min="''${freqs[0]}"
      local hw_max="''${freqs[''${#freqs[@]}-1]}"
      local target_min target_max

      if [ "$want_max" = "max" ] || [ "$want_max" -gt "$hw_max" ]; then
        target_max="$hw_max"
      elif [ "$want_max" -lt "$hw_min" ]; then
        target_max="$hw_min"
      else
        target_max="$want_max"
      fi

      if [ "$want_min" = "min" ] || [ "$want_min" -lt "$hw_min" ]; then
        target_min="$hw_min"
      elif [ "$want_min" -gt "$target_max" ]; then
        target_min="$target_max"
      else
        target_min="$want_min"
      fi

      write_sysfs "$dir/min_freq" "$hw_min"
      write_sysfs "$dir/max_freq" "$hw_max"
      write_sysfs "$dir/max_freq" "$target_max"
      write_sysfs "$dir/min_freq" "$target_min"
    }

    set_board_trip() {
      local want_type="$1" idx="$2" temp_mc="$3"
      local z ztype ttype
      for z in /sys/class/thermal/thermal_zone*; do
        [ -r "$z/type" ] || continue
        ztype="$(cat "$z/type" 2>/dev/null || true)"
        if [ "$ztype" = "$want_type" ]; then
          ttype="$(cat "$z/trip_point_''${idx}_type" 2>/dev/null || true)"
          # Safety guard: only adjust passive trip points, never critical trips
          if [ "$ttype" = "passive" ]; then
            write_sysfs "$z/trip_point_''${idx}_temp" "$temp_mc"
          fi
          return 0
        fi
      done
    }

    apply_profile() {
      case "$1" in
        gaokun3-powersave)
          # ~50% CPU cap (Windows LowPower / Android LOW_POWER), GPU capped at 500 MHz, Set A thermal
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy0 min 1209600 2000
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy4 min 1286400 2000
          set_gpu_freq min 500000000
          set_board_trip sys-therm1-thermal 0 54000
          set_board_trip sys-therm2-thermal 0 58000
          set_board_trip sys-therm3-thermal 0 58000
          set_board_trip sys-therm3-thermal 1 65000
          set_board_trip sys-therm4-thermal 0 64000
          ;;
        gaokun3-balanced-battery)
          # Windows/Android battery defaults: full CPU/GPU ceiling, 691 MHz little floor, Set A thermal
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy0 691200 max 1000
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy4 min max 1000
          set_gpu_freq min max
          set_board_trip sys-therm1-thermal 0 54000
          set_board_trip sys-therm2-thermal 0 58000
          set_board_trip sys-therm3-thermal 0 58000
          set_board_trip sys-therm3-thermal 1 65000
          set_board_trip sys-therm4-thermal 0 64000
          ;;
        gaokun3-balanced)
          # Windows/Android AC_POWER: 1.21 GHz little / 1.06 GHz big floors, Set B thermal
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy0 1209600 max 1000
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy4 1056000 max 1000
          set_gpu_freq min max
          set_board_trip sys-therm1-thermal 0 54000
          set_board_trip sys-therm2-thermal 0 58000
          set_board_trip sys-therm3-thermal 0 57000
          set_board_trip sys-therm3-thermal 1 70000
          set_board_trip sys-therm4-thermal 0 63000
          ;;
        gaokun3-performance-battery)
          # Huawei WMI THMS Set C (battery): raised board thermal envelope + 410 MHz GPU floor
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy0 1209600 max 500
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy4 1056000 max 500
          set_gpu_freq 410000000 max
          set_board_trip sys-therm1-thermal 0 60000
          set_board_trip sys-therm2-thermal 0 64000
          set_board_trip sys-therm3-thermal 0 58000
          set_board_trip sys-therm3-thermal 1 68000
          set_board_trip sys-therm4-thermal 0 64000
          ;;
        gaokun3-performance)
          # Huawei WMI THMS Set C (AC): raised board thermal envelope + 1.40 GHz big / 410 MHz GPU floor
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy0 1209600 max 500
          set_cpu_policy /sys/devices/system/cpu/cpufreq/policy4 1401600 max 500
          set_gpu_freq 410000000 max
          set_board_trip sys-therm1-thermal 0 60000
          set_board_trip sys-therm2-thermal 0 64000
          set_board_trip sys-therm3-thermal 0 57000
          set_board_trip sys-therm3-thermal 1 68000
          set_board_trip sys-therm4-thermal 0 63000
          ;;
        *)
          exit 1
          ;;
      esac
    }

    case "$action" in
      start)
        apply_profile "$profile"
        ;;
      stop)
        if [ "$extra" = "full_rollback" ]; then
          apply_profile gaokun3-balanced-battery
        fi
        ;;
      verify)
        exit 0
        ;;
      *)
        exit 0
        ;;
    esac
  '';

  # Place each TuneD profile's script.sh as a real file inside a dedicated
  # profile_dirs store root so TuneD's _safe_script_path() realpath check passes.
  gaokun3TunedProfiles = pkgs.runCommand "gaokun3-tuned-profiles" { } ''
    mk_profile() {
      local name="$1" summary="$2"
      mkdir -p "$out/$name"
      cat > "$out/$name/tuned.conf" <<EOF
    [main]
    summary=$summary

    [script]
    script=\''${i:PROFILE_DIR}/script.sh
    EOF
      cat > "$out/$name/script.sh" <<EOF
    #!${pkgs.runtimeShell}
    exec ${applyProfileScript} "$name" "\$@"
    EOF
      chmod 0755 "$out/$name/script.sh"
    }

    mk_profile gaokun3-powersave "Gaokun3 Power Saver (50% CPU cap, 500 MHz GPU cap, Set A thermal)"
    mk_profile gaokun3-balanced-battery "Gaokun3 Balanced on Battery (Windows/Android battery defaults, Set A thermal)"
    mk_profile gaokun3-balanced "Gaokun3 Balanced on AC (Windows/Android AC floors, Set B thermal)"
    mk_profile gaokun3-performance-battery "Gaokun3 Performance on Battery (Set C WMI THMS thermal, 410 MHz GPU floor)"
    mk_profile gaokun3-performance "Gaokun3 Performance on AC (Set C WMI THMS thermal, high CPU/GPU floors)"
  '';
in
{
  services.tuned = {
    enable = true;
    ppdSupport = true;
    settings = {
      profile_dirs = "${gaokun3TunedProfiles},/etc/tuned/profiles";
    };
    ppdSettings = {
      main = {
        default = "balanced";
        battery_detection = true;
      };
      profiles = {
        power-saver = "gaokun3-powersave";
        balanced = "gaokun3-balanced";
        performance = "gaokun3-performance";
      };
      battery = {
        balanced = "gaokun3-balanced-battery";
        performance = "gaokun3-performance-battery";
      };
    };
  };
}
