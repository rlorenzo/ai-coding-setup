#!/usr/bin/env bats
# Tests for the MCP auto-approve permission path in ./setup.
#
# `setup` is a single top-level script with no main guard, so sourcing it whole
# would run the installer. Everything above the argument-parsing marker is
# constants and function definitions, so the helper below sources just that
# prefix and calls the MCP functions directly.
#
# The focus is the per-tool grant syntax. Claude's own "mcp__<server>__*" is
# meaningless to Antigravity, which parses only "mcp(<server>/*)" and silently
# drops anything else from settings.json on its next launch. A regression here
# is invisible except as a permission prompt that returns every session, so
# these tests pin the translation, the detection of the translated value, and
# the idempotence of a second pass over an already-granted config.
#
# shellcheck disable=SC2030,SC2031

load test_helper

SETUP_SCRIPT="$PROJECT_ROOT/setup"

ANTIGRAVITY_DIR=".gemini/antigravity-cli"

# ---- fixtures -------------------------------------------------------------

# Extract the definition-only prefix of ./setup into a sourceable file.
setup_defs() {
    DEFS="$TEST_TMPDIR/setup-defs"
    awk '/^# ---- argument parsing/ { exit } { print }' "$SETUP_SCRIPT" > "$DEFS"
}

# Run a snippet with the ./setup definitions in scope.
with_defs() {
    setup_defs
    run bash -c "source '$DEFS'; $1"
}

# Seed Antigravity's settings.json with the given JSON.
seed_antigravity_settings() {
    mkdir -p "$HOME/$ANTIGRAVITY_DIR"
    echo "$1" > "$HOME/$ANTIGRAVITY_DIR/settings.json"
}

# Seed Antigravity's mcp_config.json with the playwright server configured.
seed_antigravity_mcp() {
    mkdir -p "$HOME/$ANTIGRAVITY_DIR"
    echo '{"mcpServers":{"playwright":{"command":"npx","args":["@playwright/mcp@0.0.82"]}}}' \
        > "$HOME/$ANTIGRAVITY_DIR/mcp_config.json"
}

# Put a no-op `antigravity` stub and an `npm` stub on PATH so configure_mcp
# proceeds. The npm stub's `install --prefix <dir> ... <pkg>@<ver>` lays down
# just the package.json install_mcp_package reads the bin script from.
stub_tools() {
    mkdir -p "$TEST_TMPDIR/bin"
    printf '#!/bin/sh\nexit 0\n' > "$TEST_TMPDIR/bin/antigravity"
    cat > "$TEST_TMPDIR/bin/npm" <<'SH'
#!/bin/sh
[ "$1" = install ] || exit 1
dir=$3; for spec; do :; done; pkg=${spec%@*}
mkdir -p "$dir/node_modules/$pkg" && echo '{"bin":{"x":"./cli.js"}}' > "$dir/node_modules/$pkg/package.json"
SH
    chmod +x "$TEST_TMPDIR/bin/antigravity" "$TEST_TMPDIR/bin/npm"
    export PATH="$TEST_TMPDIR/bin:$PATH"
}

# The script path setup installs a playwright release at, as written to config.
playwright_script() {
    setup_defs
    bash -c "source '$DEFS'; echo \"\$(mcp_package_dir @playwright/mcp@$1)/node_modules/@playwright/mcp/cli.js\""
}

# Seed Antigravity's mcp_config.json with playwright already launched by node
# from an installed release folder.
seed_antigravity_mcp_node() {
    local script
    script=$(playwright_script "$1")
    mkdir -p "$(dirname "$script")" "$HOME/$ANTIGRAVITY_DIR"
    jq -n --arg s "$script" '{mcpServers:{playwright:{command:"node",args:[$s]}}}' \
        > "$HOME/$ANTIGRAVITY_DIR/mcp_config.json"
}

# Run configure_mcp for Antigravity, answering every prompt with $1.
run_configure_antigravity() {
    setup_defs
    local answer="${1:-y}"
    run bash -c "source '$DEFS'; npm_aged_version() { echo \"\${AGED_VERSION:-0.0.82}\"; }
        configure_mcp antigravity Antigravity antigravity" <<< "$answer
$answer
$answer"
}

# Put an `npm` stub on PATH whose `npm view` prints $1 as the registry answer.
stub_npm() {
    mkdir -p "$TEST_TMPDIR/bin"
    printf '#!/bin/sh\ncat <<%s\n%s\n%s\n' "'JSON'" "$1" "JSON" > "$TEST_TMPDIR/bin/npm"
    chmod +x "$TEST_TMPDIR/bin/npm"
    export PATH="$TEST_TMPDIR/bin:$PATH"
}

# The permissions.allow array Antigravity ended up with.
antigravity_allow() {
    jq -c '.permissions.allow' "$HOME/$ANTIGRAVITY_DIR/settings.json"
}

# ---- translation ----------------------------------------------------------

@test "mcp_permission_for: Antigravity gets its own mcp(server/*) syntax" {
    with_defs 'mcp_permission_for antigravity playwright "mcp__playwright__*"'
    assert_success
    assert_output 'mcp(playwright/*)'
}

@test "mcp_permission_for: Claude keeps the pattern it was given" {
    with_defs 'mcp_permission_for claude playwright "mcp__playwright__*"'
    assert_success
    assert_output 'mcp__playwright__*'
}

@test "mcp_permission_for: an unknown tool keeps the pattern it was given" {
    with_defs 'mcp_permission_for copilot playwright "mcp__playwright__*"'
    assert_success
    assert_output 'mcp__playwright__*'
}

@test "mcp_permission_for: the server name is interpolated, not hardcoded" {
    with_defs 'mcp_permission_for antigravity boostgraph "mcp__boostgraph__*"'
    assert_success
    assert_output 'mcp(boostgraph/*)'
}

# ---- detection ------------------------------------------------------------

@test "is_mcp_permitted: the translated grant is found in Antigravity settings" {
    seed_antigravity_settings '{"permissions":{"allow":["mcp(playwright/*)"]}}'
    with_defs 'is_mcp_permitted antigravity "mcp(playwright/*)"'
    assert_success
}

@test "is_mcp_permitted: a Claude-style grant does not count for Antigravity" {
    seed_antigravity_settings '{"permissions":{"allow":["mcp__playwright__*"]}}'
    with_defs 'is_mcp_permitted antigravity "mcp(playwright/*)"'
    assert_failure
}

@test "is_mcp_permitted: an absent settings.json is not permitted" {
    with_defs 'is_mcp_permitted antigravity "mcp(playwright/*)"'
    assert_failure
}

# ---- what configure_mcp writes --------------------------------------------

@test "configure_mcp: Antigravity is offered and written the translated grant" {
    stub_tools
    seed_antigravity_mcp
    run_configure_antigravity y
    assert_success
    assert_output --partial 'mcp(playwright/*)'
    refute_output --partial 'mcp__playwright__*'
    assert_equal "$(antigravity_allow)" '["mcp(playwright/*)"]'
}

@test "configure_mcp: an existing settings.json keeps its other keys" {
    stub_tools
    seed_antigravity_mcp
    seed_antigravity_settings '{"theme":"dark"}'
    run_configure_antigravity y
    assert_success
    assert_equal "$(jq -r '.theme' "$HOME/$ANTIGRAVITY_DIR/settings.json")" 'dark'
    assert_equal "$(antigravity_allow)" '["mcp(playwright/*)"]'
}

@test "configure_mcp: declining leaves Antigravity settings untouched" {
    stub_tools
    seed_antigravity_mcp
    seed_antigravity_settings '{"theme":"dark"}'
    run_configure_antigravity n
    assert_success
    assert_output --partial 'mcp(playwright/*)'
    assert_equal "$(jq -c . "$HOME/$ANTIGRAVITY_DIR/settings.json")" '{"theme":"dark"}'
}

# ---- idempotence ----------------------------------------------------------

@test "configure_mcp: a granted Antigravity config is not offered again" {
    stub_tools
    seed_antigravity_mcp
    seed_antigravity_settings '{"permissions":{"allow":["mcp(playwright/*)"]}}'
    run_configure_antigravity y
    assert_success
    refute_output --partial 'Auto-approve permissions to add'
    assert_equal "$(antigravity_allow)" '["mcp(playwright/*)"]'
}

@test "configure_mcp: two runs leave a single grant, not a duplicate" {
    stub_tools
    seed_antigravity_mcp
    run_configure_antigravity y
    assert_success
    run_configure_antigravity y
    assert_success
    assert_equal "$(antigravity_allow)" '["mcp(playwright/*)"]'
}

# ---- the file stays usable ------------------------------------------------

@test "configure_mcp: the written Antigravity settings.json is valid JSON" {
    stub_tools
    seed_antigravity_mcp
    run_configure_antigravity y
    assert_success
    run jq empty "$HOME/$ANTIGRAVITY_DIR/settings.json"
    assert_success
}

# ---- age gate ---------------------------------------------------------------

@test "npm_aged_version: picks the newest stable release past the gate" {
    stub_npm '{"versions":["1.2.0","1.10.0","2.0.0-beta.1","3.0.0"],
      "time":{"created":"2000-01-01T00:00:00.000Z",
              "1.2.0":"2000-01-01T00:00:00.000Z",
              "1.10.0":"2000-02-01T00:00:00.000Z",
              "1.9.0":"2000-03-01T00:00:00.000Z",
              "2.0.0-beta.1":"2000-04-01T00:00:00.000Z",
              "3.0.0":"2999-01-01T00:00:00.000Z"}}'
    with_defs 'npm_aged_version some-pkg'
    assert_success
    # 3.0.0 is too new, the beta is a prerelease, and 1.9.0 was unpublished.
    assert_output '1.10.0'
}

@test "npm_aged_version: unwraps npm 12's array output" {
    stub_npm '[{"versions":["1.0.0"],"time":{"1.0.0":"2000-01-01T00:00:00.000Z"}}]'
    with_defs 'npm_aged_version some-pkg'
    assert_success
    assert_output '1.0.0'
}

@test "npm_aged_version: fails when no release is old enough" {
    stub_npm '{"versions":"1.0.0","time":{"1.0.0":"2999-01-01T00:00:00.000Z"}}'
    with_defs 'npm_aged_version some-pkg'
    assert_failure
    assert_output ''
}

@test "configure_mcp: an older configured release is offered the aged one" {
    stub_tools
    seed_antigravity_mcp_node 0.0.82
    AGED_VERSION=0.0.86 run_configure_antigravity y
    assert_success
    assert_output --partial '@playwright/mcp@0.0.86'
    assert_equal "$(jq -c '.mcpServers.playwright | [.command, .args]' "$HOME/$ANTIGRAVITY_DIR/mcp_config.json")" \
        "$(jq -nc --arg s "$(playwright_script 0.0.86)" '["node", [$s]]')"
}

@test "configure_mcp: an npx-launched server is moved to node, with no cmd wrapper" {
    stub_tools
    seed_antigravity_mcp
    run_configure_antigravity y
    assert_success
    assert_equal "$(jq -c '.mcpServers.playwright | [.command, .args]' "$HOME/$ANTIGRAVITY_DIR/mcp_config.json")" \
        "$(jq -nc --arg s "$(playwright_script 0.0.82)" '["node", [$s]]')"
    assert [ -f "$(dirname "$(playwright_script 0.0.82)")/package.json" ]
}

@test "configure_mcp: the current release is not offered again" {
    stub_tools
    seed_antigravity_mcp_node 0.0.82
    run_configure_antigravity y
    assert_success
    assert_output --partial 'MCP servers already configured'
}

@test "configure_mcp: a deleted install folder is offered again" {
    stub_tools
    seed_antigravity_mcp_node 0.0.82
    rm -rf "$HOME/.ai-coding-setup"
    run_configure_antigravity y
    assert_success
    assert_output --partial 'MCP servers to add or update'
}

@test "configure_mcp: Enter accepts adding servers" {
    stub_tools
    seed_antigravity_mcp
    setup_defs
    # Enter alone, not run_configure_antigravity, which turns '' into y.
    run bash -c "source '$DEFS'; npm_aged_version() { echo 0.0.82; }
        configure_mcp antigravity Antigravity antigravity" <<< $'\n\n'
    assert_success
    assert_equal "$(jq -c '.mcpServers.playwright | [.command, .args]' "$HOME/$ANTIGRAVITY_DIR/mcp_config.json")" \
        "$(jq -nc --arg s "$(playwright_script 0.0.82)" '["node", [$s]]')"
}

@test "configure_mcp: closed input adds nothing" {
    stub_tools
    seed_antigravity_mcp
    setup_defs
    run bash -c "source '$DEFS'; npm_aged_version() { echo 0.0.82; }
        configure_mcp antigravity Antigravity antigravity" < /dev/null
    assert_success
    assert_output --partial 'Skipped Antigravity MCP servers'
    assert [ ! -e "$HOME/.ai-coding-setup" ]
}

@test "configure_mcp: Enter keeps a custom entry, and its args are not printed" {
    stub_tools
    mkdir -p "$HOME/$ANTIGRAVITY_DIR"
    local config="$HOME/$ANTIGRAVITY_DIR/mcp_config.json"
    echo '{"mcpServers":{"playwright":{"command":"npx","args":["@playwright/mcp@0.0.80","--token=s3cret"]}}}' > "$config"
    cp "$config" "$TEST_TMPDIR/before.json"
    setup_defs
    run bash -c "source '$DEFS'; npm_aged_version() { echo 0.0.82; }
        configure_mcp antigravity Antigravity antigravity" <<< $'\n\n'
    assert_success
    assert_output --partial 'is not one this setup recognizes as its own'
    refute_output --partial 's3cret'
    run diff "$config" "$TEST_TMPDIR/before.json"
    assert_success
    run_configure_antigravity y
    assert_equal "$(jq -c '.mcpServers.playwright.args' "$config")" \
        "$(jq -nc --arg s "$(playwright_script 0.0.82)" '[$s]')"
}

@test "prune_mcp_releases: keeps a release launched through another spelling of the store" {
    local store="$HOME/.ai-coding-setup/mcp" release="@playwright/mcp@0.0.82" spelling
    mkdir -p "$HOME/$ANTIGRAVITY_DIR"
    for spelling in "$store//$release/" "$store/./$release/" "/some/link/to/mcp/$release/" "$store/$release//" "$store/$release/./"; do
        mkdir -p "$store/@playwright/mcp@0.0.82/node_modules" "$store/@playwright/mcp@0.0.8/node_modules"
        echo "{\"mcpServers\":{\"playwright\":{\"command\":\"node\",\"args\":[\"${spelling}node_modules/@playwright/mcp/cli.js\"]}}}" \
            > "$HOME/$ANTIGRAVITY_DIR/mcp_config.json"
        with_defs 'prune_mcp_releases'
        assert_success
        assert [ -d "$store/@playwright/mcp@0.0.82" ]
        assert [ ! -e "$store/@playwright/mcp@0.0.8" ]
    done
}

@test "MCP_HOME: a relative path is made absolute, an absolute one is kept" {
    cd "$TEST_TMPDIR"
    local value want
    while IFS='|' read -r value want; do
        export MCP_HOME="$value"
        with_defs "echo \"\$MCP_HOME\""
        assert_output "$want"
    done <<EOF
store|$PWD/store
/abs/store|/abs/store
C:/store|C:/store
EOF
}

@test "is_mcp_setup_entry: tells setup's JSON entries from the user's" {
    mkdir -p "$HOME/$ANTIGRAVITY_DIR"
    local entry want script
    script=$(playwright_script 0.0.80)
    while IFS='|' read -r want entry; do
        echo "{\"mcpServers\":{\"playwright\":$entry}}" > "$HOME/$ANTIGRAVITY_DIR/mcp_config.json"
        with_defs "parse_mcp_server \"\${MCP_SERVERS[0]}\"; is_mcp_setup_entry antigravity && echo setup || echo user"
        assert_output "$want"
    done <<EOF
setup|{"command":"npx","args":["@playwright/mcp@latest"]}
setup|{"command":"cmd","args":["/c","npx","@playwright/mcp@0.0.80"]}
setup|{"type":"stdio","command":"node","args":["$script"],"env":{}}
user|{"command":"node","args":["/old/store/@playwright/mcp@0.0.80/node_modules/@playwright/mcp/cli.js"]}
user|{"command":"node","args":["$script","--headless"]}
user|{"command":"node","args":["/opt/my-mcp/cli.js"]}
user|{"command":"npx","args":["@playwright/mcp@0.0.80"],"env":{"A":"b"}}
user|{"command":"my-server"}
user|{"url":"http://localhost:8931/mcp"}
EOF
}

@test "is_mcp_setup_entry: tells setup's Codex entries from the user's" {
    mkdir -p "$HOME/.codex"
    local extra want
    while IFS='|' read -r want extra; do
        printf '[mcp_servers.playwright]\ncommand = "npx"\nargs = ["@playwright/mcp@0.0.80"]\n%b\n[mcp_servers.other]\ncwd = "x"\n' \
            "$extra" > "$HOME/.codex/config.toml"
        with_defs "parse_mcp_server \"\${MCP_SERVERS[0]}\"; is_mcp_setup_entry codex && echo setup || echo user"
        assert_output "$want"
    done <<'EOF'
setup|
setup|# a comment
user|startup_timeout_sec = 30
user|\n[mcp_servers.playwright.env]\nA = "b"
EOF
}

@test "configure_mcp: with no release past the gate, nothing is configured" {
    stub_tools
    seed_antigravity_mcp
    setup_defs
    run bash -c "source '$DEFS'; npm_aged_version() { return 1; }
        configure_mcp antigravity Antigravity antigravity" <<< "y"
    assert_success
    assert_output --partial 'Skipping Antigravity MCP servers'
    assert_equal "$(jq -c '.mcpServers.playwright.args' "$HOME/$ANTIGRAVITY_DIR/mcp_config.json")" \
        '["@playwright/mcp@0.0.82"]'
}

@test "is_mcp_current: codex only matches args inside the server's own table" {
    mkdir -p "$HOME/.codex"
    cat > "$HOME/.codex/config.toml" <<'TOML'
[mcp_servers.playwright]
command = "npx"
# args = ["@playwright/mcp@0.0.86"]
args = ["@playwright/mcp@0.0.82"]

[mcp_servers.other]
args = ["@playwright/mcp@0.0.86"]
TOML
    with_defs 'is_mcp_current codex playwright @playwright/mcp@0.0.86'
    assert_failure
    with_defs 'is_mcp_current codex playwright @playwright/mcp@0.0.82'
    assert_success
}

@test "is_mcp_current: a folder arg matches a script inside it, not a sibling release" {
    mkdir -p "$HOME/.codex"
    cat > "$HOME/.codex/config.toml" <<'TOML'
[mcp_servers.playwright]
command = "node"
args = ["/mcp/@playwright/mcp@0.0.86/node_modules/@playwright/mcp/cli.js"]
TOML
    with_defs 'is_mcp_current codex playwright /mcp/@playwright/mcp@0.0.86/'
    assert_success
    with_defs 'is_mcp_current codex playwright /mcp/@playwright/mcp@0.0.8/'
    assert_failure
}

@test "prune_mcp_releases: removes only releases no MCP config launches" {
    # 0.0.86 is in use, 0.0.8 is a prefix of it, 0.0.82 is unused.
    seed_antigravity_mcp_node 0.0.86
    mkdir -p "$(dirname "$(playwright_script 0.0.8)")" "$(dirname "$(playwright_script 0.0.82)")"
    with_defs 'prune_mcp_releases'
    assert_success
    assert [ -d "$(dirname "$(playwright_script 0.0.86)")" ]
    assert [ ! -e "$(playwright_script 0.0.8 | sed 's|/node_modules/.*||')" ]
    assert [ ! -e "$(playwright_script 0.0.82 | sed 's|/node_modules/.*||')" ]
}
