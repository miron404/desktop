"""Read Linux counters and print a single tab-separated sample for AwesomeWM."""

import sys
from pathlib import Path


def read(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return ""


def number(path):
    value = read(path)
    return int(value) if value.isdecimal() else None


def cpu():
    line = read("/proc/stat").partition("\n")[0].split()
    if not line or line[0] != "cpu" or len(line) < 6:
        return {}
    counters = [int(value) for value in line[1:9]]
    return {"cpu_total": sum(counters), "cpu_idle": counters[3] + counters[4]}


def memory():
    fields = {}
    for line in read("/proc/meminfo").splitlines():
        name, _, value = line.partition(":")
        if value.strip():
            fields[name] = int(value.split()[0])
    return {"mem_total": fields.get("MemTotal"), "mem_available": fields.get("MemAvailable")}


def temperature():
    values = []
    for device in Path("/sys/class/hwmon").glob("hwmon*"):
        name = read(device / "name")
        if name in {"coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz", "x86_pkg_temp"}:
            for sensor in device.glob("temp*_input"):
                value = number(sensor)
                if value is not None and value <= 150000:
                    values.append(value)
    if not values:
        for zone in Path("/sys/class/thermal").glob("thermal_zone*"):
            name = read(zone / "type").lower()
            if "cpu" in name or "pkg" in name or "acpitz" in name:
                value = number(zone / "temp")
                if value is not None and value <= 150000:
                    values.append(value)
    return {"temperature": round(max(values) / 1000) if values else None}


def network(interface):
    if not interface:
        for line in read("/proc/net/route").splitlines()[1:]:
            fields = line.split()
            if len(fields) >= 4 and fields[1] == "00000000" and int(fields[3], 16) & 1:
                interface = fields[0]
                break
    if not interface:
        for line in read("/proc/net/ipv6_route").splitlines():
            fields = line.split()
            if len(fields) >= 10 and fields[0] == "0" * 32 and fields[1] == "00" and fields[-1] != "lo":
                interface = fields[-1]
                break
    if not interface:
        interface = next((entry.name for entry in Path("/sys/class/net").glob("*")
                          if entry.name != "lo" and read(entry / "operstate") == "up"), "")
    if not interface or "/" in interface or interface in {".", ".."}:
        return {}
    stats = Path("/sys/class/net") / interface / "statistics"
    return {"interface": interface, "rx_bytes": number(stats / "rx_bytes"), "tx_bytes": number(stats / "tx_bytes")}


def battery():
    values, capacities, statuses = [], [], []
    for supply in Path("/sys/class/power_supply").glob("*"):
        if read(supply / "type") != "Battery" or read(supply / "scope") == "Device" or read(supply / "present") == "0":
            continue
        capacity = number(supply / "capacity")
        if capacity is not None:
            capacities.append(capacity)
        status = read(supply / "status")
        if status:
            statuses.append(status)
        now, full = number(supply / "energy_now"), number(supply / "energy_full")
        if now is not None and full:
            values.append((now, full))
    if values and len(values) == len(statuses):
        level = round(sum(now for now, _ in values) / sum(full for _, full in values) * 100)
    else:
        level = round(sum(capacities) / len(capacities)) if capacities else None
    if level is not None:
        level = max(0, min(100, level))
    status = next((candidate for candidate in ("Charging", "Discharging", "Full", "Not charging")
                   if candidate in statuses), None)
    return {"battery": level, "battery_status": status}


sample = cpu() | memory() | temperature() | network(sys.argv[1] if len(sys.argv) > 1 else "") | battery()
for key, value in sample.items():
    if value is not None:
        print(f"{key}\t{value}")
