# Adds apps to <spatializer-whitelist> and takes others out. ColorOS turns the stereo songs of the apps in it into spatial audio;
# it never looks there for multichannel songs. policy_xml.awk has checked the document and left this section alone.
# This runs whenever the switch is used, so unlike policy_xml.awk it reads only the section itself.
# packages = apps to add, drop = apps to take out, models = apps whose entry may be copied, the preferred one first.
{ if (section == "" && !closed) scan_open($0 "\n"); else if (!closed) scan_close($0 "\n"); else printf "%s\n", $0; }

function scan_open(line,    at) {
    if (!(at = index(line, "<spatializer-whitelist>"))) { printf "%s", line; return; }
    at += length("<spatializer-whitelist>");
    printf "%s", substr(line, 1, at - 1);
    section = " ";
    scan_close(substr(line, at));
}

function scan_close(line,    at, added) {
    if (!(at = index(line, "</spatializer-whitelist>"))) { section = section line; return; }
    section = substr(section, 2) substr(line, 1, at - 1);
    added = additions();        # before the entry it copies may be taken out
    take_out();
    printf "%s%s%s", section, added, substr(line, at);
    closed = 1;
}

function entry(name) {
    gsub(/\./, "[.]", name);
    return match(section, "<name>[ \t\r\n]*" name "[ \t\r\n]*</name>");
}

function take_out(    n, i, list, rest) {
    n = split(drop, list, " ");
    for (i = 1; i <= n; i++) while (entry(list[i])) {
        rest = substr(section, RSTART + RLENGTH);
        section = substr(section, 1, RSTART - 1);
        sub(/[ \t\r\n]*$/, "", section);
        sub(/^[ \t\r\n]*<attribute>[^<]*<\/attribute>/, "", rest);
        section = section rest;
    }
}

function additions(    n, i, list, rest, attribute, result) {
    n = split(models, list, " ");
    for (i = 1; i <= n && attribute == ""; i++) {
        if (!entry(list[i])) continue;
        rest = substr(section, RSTART + RLENGTH);
        if (match(rest, /^[ \t\r\n]*<attribute>[^<]*<\/attribute>/)) {
            attribute = substr(rest, 1, RLENGTH);
            sub(/^[ \t\r\n]*/, "", attribute);
        }
    }
    if (attribute == "") return "";
    n = split(packages, list, " ");
    for (i = 1; i <= n; i++) {
        if (!entry(list[i])) result = result "\n        <name>" list[i] "</name>\n        " attribute "\n";
    }
    return result;
}

END { if (section != "" && !closed) exit 1; }
