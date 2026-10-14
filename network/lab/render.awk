# Turns a RouterOS export into a startup config for a CHR node in the lab.
#
#   awk -f render.awk ../xavi-baseline.rsc > rendered/xavi.rsc
#
# Three things happen:
#
# 1. A preamble renames the CHR's interfaces to the real device's port names,
#    taken from the "# model = ..." line of the export. vrnetlab reserves CHR's
#    ether1 for management, so it becomes "mgmt" and everything shifts down by
#    one: CHR ether2 -> ether1, ..., CHR ether10 -> sfp-sfpplus1 on a CRS310.
#    In containerlab terms: node "ethN" is the Nth port of the real device.
#
# 2. Every command is wrapped in :parse + on-error, so a line CHR does not
#    understand (switch chip, wifi, routerboard, ...) is skipped and logged as
#    "lab-skip" instead of aborting the whole import at that line.
#
# 3. "find default-name=X" becomes "find name=X" -- after the renaming the
#    default-name of the CHR ports no longer matches the real device.
#
# With -v keys=FILE, the SSH public keys in FILE are added for admin.

function preamble(model,    ports, n, i, k) {
    if (model == "CRS310-8G+2S+")
        ports = "ether1 ether2 ether3 ether4 ether5 ether6 ether7 ether8 sfp-sfpplus1 sfp-sfpplus2"
    else if (model == "C53UiG+5HPaxD2HPaxD")   # hAP ax^3
        ports = "ether1 ether2 ether3 ether4 ether5"
    else {
        print "render.awk: unknown model '" model "' in " FILENAME ", add its ports to preamble()" > "/dev/stderr"
        exit 1
    }
    n = split(ports, p, " ")
    print "# --- lab preamble (render.awk) ------------------------------------------"
    print "/interface ethernet set [find default-name=ether1] name=mgmt"
    for (i = 1; i <= n; i++)
        print "/interface ethernet set [find default-name=ether" i + 1 "] name=" p[i]
    # Keeps SSH/Winbox on the mgmt port reachable whatever the config's input
    # chain does. Added first, so it stays above everything the config appends.
    print "/ip firewall filter add chain=input in-interface=mgmt action=accept comment=\"lab: mgmt\""
    # CHR's own first-boot default; the real devices have no such client.
    print "/ip dhcp-client remove [find interface=mgmt]"
    # SSH public keys for admin, one per line in the file passed as -v keys=...
    if (keys != "")
        while ((getline k < keys) > 0)
            if (k ~ /^(ssh-rsa|ssh-ed25519) /)   # the key types RouterOS accepts
                { start = 0; emit("/user ssh-keys add user=admin key=\"" k "\"") }
    print "# --- config ---------------------------------------------------------------"
}

function esc(s) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    gsub(/\$/, "\\$", s)
    return s
}

function emit(cmd,    e) {
    gsub(/find default-name=/, "find name=", cmd)
    e = esc(cmd)
    printf ":do { :local c [:parse \"%s\"]; $c } on-error={ :log warning \"lab-skip L%d: %s\" }\n", e, start, e
}

/^# model = / && !done { model = substr($0, 11); sub(/[ \r]+$/, "", model) }

# The export header comes first; the preamble goes in right after it.
!/^#/ && !done { if (model == "") { print "render.awk: no '# model =' line in " FILENAME > "/dev/stderr"; exit 1 }
                 preamble(model); done = 1 }

/^#/ || /^[ \t]*$/ { next }

{
    line = $0
    sub(/\r$/, "", line)
    if (buf == "") start = FNR
    # non-terse exports wrap long lines with a trailing backslash
    if (line ~ /\\$/) { sub(/\\$/, "", line); sub(/^[ \t]+/, "", line); buf = buf line; next }
    sub(/^[ \t]+/, "", line)
    line = buf line
    buf = ""

    if (line ~ /^\//) {
        # "/ipv6 nd" on its own sets the context for the following lines
        if (line !~ / (add|set|remove|print|enable|disable|unset|edit|reset[a-z-]*)( |$)/) { ctx = line; next }
        ctx = ""
        emit(line)
    } else if (ctx != "") {
        emit(ctx " " line)
    } else {
        emit(line)
    }
}

END { if (done) print ":log info \"lab: config import finished\"" }
