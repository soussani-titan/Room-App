#!/usr/bin/env python3
"""Writes the places of all time zones, from the public domain tz database.

usage: scripts/timezones.py [/usr/share/zoneinfo] > Packages/Core/Sources/SDCore/TimeZonePlaces.swift
"""
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/zoneinfo"


def degrees(text):
    """+DDMM or +DDDMMSS"""
    sign = -1 if text[0] == "-" else 1
    digits = text[1:]
    whole = 3 if len(digits) in (5, 7) else 2
    value = int(digits[:whole]) + int(digits[whole : whole + 2]) / 60
    return round(sign * value, 1)


places = {}
for line in open(f"{root}/zone.tab"):
    if line.startswith("#"):
        continue
    _, place, zone = line.split("\t")[:3]
    latitude, longitude = re.match(r"([+-]\d+)([+-]\d+)", place).groups()
    places[zone.strip()] = (degrees(latitude), degrees(longitude))
for line in open(f"{root}/tzdata.zi"):
    parts = line.split()
    # Old names, which iOS still uses for some places.
    if parts[0] == "L" and "/" in parts[2] and parts[1] in places:
        places.setdefault(parts[2], places[parts[1]])
skip = ("Etc/", "US/", "Canada/", "Brazil/", "Mexico/", "Chile/", "SystemV/")
rows = [f"{z} {a:g} {o:g}" for z, (a, o) in sorted(places.items()) if not z.startswith(skip)]
print("// Made by scripts/timezones.py from the tz database, which is in the public domain.")
print("extension TimeZonePlaces {")
print('    static let table = """')
for row in rows:
    print(f"        {row}")
print('        """')
print("}")
