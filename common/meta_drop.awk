# Leaves the entries of the apps in packages out of Meta_Audio_Policy.xml. Holographic audio handles the
# stereo songs of the apps in it and lets those of all others pass, so an app without spatial audio for stereo
# songs is not there.
# policy_xml.awk has added every app; policy.sh passes an app of the system's own policy only when the user
# switched off its spatial audio.
BEGIN { n = split(packages, list, " "); for (i = 1; i <= n; i++) drop[list[i]] = 1; }
{ line = $0 "\n"; while (line != "") line = step(line); }

function step(line,    at, name) {
    if (!inside) {
        if (!(at = index(line, "<MetaAudioItem>"))) { printf "%s", line; return ""; }
        printf "%s", substr(line, 1, at - 1);
        inside = 1; block = "";
        line = substr(line, at);
    }
    if (!(at = index(line, "</MetaAudioItem>"))) { block = block line; return ""; }
    at += length("</MetaAudioItem>");
    block = block substr(line, 1, at - 1);
    inside = 0;
    name = block;
    sub(/^.*<name>[ \t\r\n]*/, "", name); sub(/[ \t\r\n]*<\/name>.*$/, "", name);
    if (!(name in drop)) printf "%s", block;
    return substr(line, at);
}

END { if (inside) exit 1; }
