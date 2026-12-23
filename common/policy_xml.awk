# Shared, conservative parser for the supported ColorOS policy XML format.
# Keep the original document and insert at token boundaries; never rebuild OEM fields.
BEGIN {
    if (mode == "") mode = "patch";
    if (model == "") model = "com.tencent.qqmusic";
    if (mode != "version") {
        n = split(packages, raw_packages, /[[:space:]]+/);
        for (i = 1; i <= n; i++) {
            p = raw_packages[i];
            if (p == "") continue;
            if (p !~ /^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$/) {
                fail("invalid package: " p);
                break;
            }
            if (!package_seen[p]++) package_list[++package_count] = p;
        }
        if (!package_count) fail("no packages configured");
    }
}
{ document = document $0 "\n"; }

function fail(message) {
    if (!failed) print "policy XML: " message > "/dev/stderr";
    failed = 1;
    return 0;
}

function trim(value) {
    sub(/^[[:space:]]+/, "", value);
    sub(/[[:space:]]+$/, "", value);
    return value;
}

function entities_ok(value,    pos, tail) {
    while ((pos = index(value, "&")) > 0) {
        tail = substr(value, pos);
        if (!match(tail, /^&(amp|lt|gt|quot|apos|#[0-9]+|#x[0-9A-Fa-f]+);/)) return 0;
        value = substr(tail, RLENGTH + 1);
    }
    return 1;
}

function tag_end(start,    pos, c, quote) {
    quote = "";
    for (pos = start + 1; pos <= length(document); pos++) {
        c = substr(document, pos, 1);
        if (quote != "") {
            if (c == quote) quote = "";
        } else if (c == "\"" || c == "'") {
            quote = c;
        } else if (c == ">") {
            return pos;
        } else if (c == "<") {
            return 0;
        }
    }
    return 0;
}

function attributes_ok(value,    attr, quote, pos, content, key) {
    for (key in attribute_seen) delete attribute_seen[key];
    while (trim(value) != "") {
        if (value !~ /^[[:space:]]/) return 0;
        value = trim(value);
        if (!match(value, /^[A-Za-z_][A-Za-z0-9_.:-]*/)) return 0;
        attr = substr(value, 1, RLENGTH);
        if (attribute_seen[attr]++) return 0;
        value = trim(substr(value, RLENGTH + 1));
        if (substr(value, 1, 1) != "=") return 0;
        value = trim(substr(value, 2));
        quote = substr(value, 1, 1);
        if (quote != "\"" && quote != "'") return 0;
        value = substr(value, 2);
        pos = index(value, quote);
        if (!pos) return 0;
        content = substr(value, 1, pos - 1);
        if (index(content, "<") || !entities_ok(content)) return 0;
        value = substr(value, pos + 1);
    }
    return 1;
}

function parse_document(    pos, rel, start, end, token, body, name, text, empty) {
    pos = 1;
    while (pos <= length(document)) {
        rel = index(substr(document, pos), "<");
        start = rel ? pos + rel - 1 : length(document) + 1;
        text = substr(document, pos, start - pos);
        if ((!depth && trim(text) != "") || !entities_ok(text)) return fail("invalid text outside a tag");
        if (!rel) break;
        if (substr(document, start, 4) == "<!--") {
            rel = index(substr(document, start + 4), "-->");
            if (!rel) return fail("unterminated comment");
            if (index(substr(document, start + 4, rel - 1), "--")) return fail("invalid comment");
            pos = start + 4 + rel - 1 + 3;
            continue;
        }
        if (substr(document, start, 9) == "<![CDATA[") {
            if (!depth) return fail("CDATA outside root");
            rel = index(substr(document, start + 9), "]]>");
            if (!rel) return fail("unterminated CDATA");
            pos = start + 9 + rel - 1 + 3;
            continue;
        }
        if (substr(document, start, 2) == "<?") {
            rel = index(substr(document, start + 2), "?>");
            if (!rel) return fail("unterminated processing instruction");
            pos = start + 2 + rel - 1 + 2;
            continue;
        }
        if (substr(document, start, 2) == "<!") return fail("unsupported declaration");
        end = tag_end(start);
        if (!end) return fail("unterminated tag");
        token = substr(document, start, end - start + 1);
        if (substr(token, 1, 2) == "</") {
            name = trim(substr(token, 3, length(token) - 3));
            if (name !~ /^[A-Za-z_][A-Za-z0-9_.:-]*$/ || !depth || stack[depth] != name) return fail("mismatched closing tag: " name);
            policy_close(name, depth, opened[depth], open_end[depth], start, end);
            if (failed) return 0;
            if (depth == 1) { root_closed++; root_close = start; }
            delete stack[depth]; delete opened[depth]; delete open_end[depth];
            depth--;
        } else {
            body = substr(token, 2, length(token) - 2);
            empty = body ~ /\/[[:space:]]*$/;
            if (empty) sub(/\/[[:space:]]*$/, "", body);
            if (!match(body, /^[A-Za-z_][A-Za-z0-9_.:-]*/)) return fail("invalid opening tag");
            name = substr(body, 1, RLENGTH);
            if (!attributes_ok(substr(body, RLENGTH + 1))) return fail("invalid attributes in " name);
            depth++;
            if (depth == 1 && (++root_seen != 1 || name != "filter-conf")) return fail("expected one filter-conf root");
            stack[depth] = name; opened[depth] = start; open_end[depth] = end;
            policy_open(name, depth, start);
            if (empty) {
                policy_close(name, depth, start, end, end, end);
                if (depth == 1) { root_closed++; root_close = start; }
                delete stack[depth]; delete opened[depth]; delete open_end[depth];
                depth--;
            }
        }
        pos = end + 1;
    }
    if (depth || root_seen != 1 || root_closed != 1) return fail("incomplete XML document");
    if (version_count != 1 || version !~ /^[0-9]+$/ || version + 0 <= 0 || version + 0 > 2147483647) return fail("expected one positive integer version");
    return !failed;
}

function policy_open(name, level, start) {
    if (level == 2) {
        section_id++;
        last_name = "";
        if (kind == "meta_audio" && name == "MetaAudioItem") {
            item_start = start; item_name = ""; item_names = 0;
        }
    }
}

function add_insertion(pos, value) {
    if (value != "") { insert_at[++insert_count] = pos; insert_text[insert_count] = value; }
}

function policy_close(name, level, start, opening_end, closing_start, end,    value, raw, j, pkg, addition) {
    value = trim(substr(document, opening_end + 1, closing_start - opening_end - 1));
    if (level == 2 && name == "version") { version_count++; version = value; }
    if (mode == "version") return;
    if (kind == "multimedia") {
        if (level == 3 && name == "name") {
            last_name = value;
            existing[section_id SUBSEP value] = 1;
            if (value == model) model_seen[section_id] = 1;
        }
        if (level == 3 && name == "attribute" && last_name == model) {
            raw = substr(document, start, end - start + 1);
            if (template[section_id] != "" && template[section_id] != raw) { fail("ambiguous attributes of " model); return; }
            template[section_id] = raw;
        }
        if (level == 2 && model_seen[section_id]) {
            if (template[section_id] == "") { fail("attribute of " model " missing in " name); return; }
            template_count++;
            # The user decides about this one, see stereo_spatial.awk.
            if (name == "spatializer-whitelist") return;
            # An exception made for NetEase alone: its songs are mixed even before enough of them has arrived.
            if (name == "force-mix-whitelist") return;
            # Settings for the processes of the model app itself mean nothing for another app.
            if (index(template[section_id], model)) return;
            addition = "";
            for (j = 1; j <= package_count; j++) {
                pkg = package_list[j];
                if (!existing[section_id SUBSEP pkg]) addition = addition "\n        <name>" pkg "</name>\n        " template[section_id] "\n";
            }
            add_insertion(closing_start, addition);
        }
    } else if (kind == "meta_audio") {
        if (level == 3 && name == "name" && stack[2] == "MetaAudioItem") {
            item_names++; item_name = value;
            item_name_from = opening_end + 2 - item_start;
            item_name_to = closing_start - item_start + 1;
        }
        if (level == 2 && name == "MetaAudioItem") {
            if (item_names != 1) { fail("MetaAudioItem must have one name"); return; }
            meta_existing[item_name] = 1;
            raw = substr(document, start, end - start + 1);
            if (item_name == model && meta_template == "") {
                meta_template = raw; meta_from = item_name_from; meta_to = item_name_to;
            }
        }
    } else fail("unknown policy kind");
}

function finish_patch(    j, pkg, addition, clone) {
    if (kind == "multimedia") {
        if (!template_count) { missing = 1; return fail(model " not found"); }
    } else if (kind == "meta_audio") {
        if (meta_template == "") { missing = 1; return fail(model " not found"); }
        addition = "";
        for (j = 1; j <= package_count; j++) {
            pkg = package_list[j];
            if (meta_existing[pkg]) continue;
            clone = substr(meta_template, 1, meta_from - 1) pkg substr(meta_template, meta_to);
            addition = addition "\n    " clone "\n";
        }
        add_insertion(root_close, addition);
    }
    return !failed;
}

END {
    if (failed || !parse_document()) exit 1;
    if (mode == "version") { print version; exit 0; }
    if (!finish_patch()) exit missing ? 3 : 1;
    cursor = 1;
    for (i = 1; i <= insert_count; i++) {
        printf "%s%s", substr(document, cursor, insert_at[i] - cursor), insert_text[i];
        cursor = insert_at[i];
    }
    printf "%s", substr(document, cursor);
}
