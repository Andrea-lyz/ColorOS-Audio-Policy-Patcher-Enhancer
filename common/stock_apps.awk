# The apps the system's own policies know: "stock|full|package package ..." for those that have everything the three
# template apps have in common, "stock|part|package ..." for those that have some of it. Reads the untouched policies, one after
# the other; each has its own root element. Only names are looked at, policy_xml.awk has checked the documents.
BEGIN {
    RS = "<";
    n = split("com.heytap.music com.tencent.qqmusic com.netease.cloudmusic", list, " ");
    for (i = 1; i <= n; i++) model[list[i]] = 1;
}
comment { if (index($0, "-->")) comment = 0; next; }
/^!--/ { if (!index($0, "-->")) comment = 1; next; }
/^\// { depth--; next; }
!/^[A-Za-z_]/ { next; }
{
    tag = $0; sub(/[ \t\r\n\/>].*/, "", tag);
    if (++depth == 1) file++;
    if (depth == 2) section = tag;
    if (depth == 3 && tag == "name") {
        name = $0; sub(/^[^>]*>[ \t\r\n]*/, "", name); sub(/[ \t\r\n]*$/, "", name);
        if (name ~ /^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$/) has[file SUBSEP section SUBSEP name] = 1;
    }
    if ($0 ~ /^[^>]*\/>/) depth--;
}
END {
    for (key in has) {
        split(key, k, SUBSEP);
        if (!(k[3] in model)) continue;
        models[k[1] SUBSEP k[2]]++;
        if (!seen[k[1] SUBSEP k[3]]++) known[k[1]]++;
    }
    for (key in models) { split(key, k, SUBSEP); if (models[key] == known[k[1]]) { common[key] = 1; total++; } }
    for (key in has) { split(key, k, SUBSEP); if ((k[1] SUBSEP k[2]) in common) count[k[3]]++; }
    for (name in count) {
        kind = count[name] == total ? "full" : "part";
        names[kind] = names[kind] (names[kind] == "" ? "" : " ") name;
    }
    for (kind in names) print "stock|" kind "|" names[kind];
}
