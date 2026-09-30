#!/bin/zsh
# Local multiplayer test rig for one person on this Mac: a no-Steam dedicated server plus up to two no-Steam game
# clients, each with its own cache folder under ~/ZomboidTest so the normal ~/Zomboid (and Steam) is never touched.
#
#   scripts/mptest.sh server          start the server (first run creates it; admin / admin)
#   scripts/mptest.sh client a        start client A (log in as admin / admin)
#   scripts/mptest.sh client b        start client B (log in as any new name, e.g. bob / bob)
#   scripts/mptest.sh reset           delete the test server's world (keeps settings and accounts)
#
# Connect each client from Join > add a server: IP 127.0.0.1, port 16261, the username and password above.
# Extra arguments after "client a|b" go to the game, e.g. "scripts/mptest.sh client a -debug".
# Env: PZ_TEST_MODS="TienGiveItemMP ZomboidFixesB42" (mod ids = folder names in ~/Zomboid/Workshop),
#      PZ_TEST_ROOT (default ~/ZomboidTest), PZ_TEST_SERVER (default modtest).

set -e

APP="$HOME/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app/Contents"
JAVA="$APP/PlugIns/jre-aarch64/Contents/Home/bin/java"
WORKSHOP="$HOME/Zomboid/Workshop"
ROOT="${PZ_TEST_ROOT:-$HOME/ZomboidTest}"
SERVER_NAME="${PZ_TEST_SERVER:-modtest}"
MODS=(${=PZ_TEST_MODS:-TienGiveItemMP})

JVM_COMMON=(
    -Djava.awt.headless=true
    --enable-native-access=ALL-UNNAMED
    --add-exports=java.base/jdk.internal.misc=ALL-UNNAMED
    -Dzomboid.steam=0
    -Dzomboid.znetlog=1
    -XX:+UseZGC
    -XX:-OmitStackTraceInFastThrow
    -Djava.library.path=.
    -classpath .:projectzomboid.jar
)

# Without Steam the game only looks for mods in <cachedir>/mods, so link each mod there.
link_mods() {
    mkdir -p "$1/mods"
    for mod in $MODS; do
        local src="$WORKSHOP/$mod/Contents/mods/$mod"
        if [[ ! -d "$src" ]]; then
            echo "Mod folder not found: $src" >&2
            exit 1
        fi
        ln -sfn "$src" "$1/mods/$mod"
    done
}

run_server() {
    local dir="$ROOT/server"
    link_mods "$dir"
    local ini="$dir/Server/$SERVER_NAME.ini"
    local modList="${(j:;:)MODS}"
    if [[ ! -f "$ini" ]]; then
        mkdir -p "$dir/Server"
        printf 'Mods=%s\nWorkshopItems=\nPublic=false\nOpen=true\nUPnP=false\n' "$modList" > "$ini"
    else
        sed -i '' -e "s/^Mods=.*/Mods=$modList/" -e 's/^UPnP=.*/UPnP=false/' "$ini"
    fi
    echo "Server '$SERVER_NAME' with mods: $modList  (config: $ini)"
    cd "$APP/Java"
    exec "$JAVA" $JVM_COMMON -Xmx3072m zombie.network.GameServer \
        -nosteam -cachedir="$dir" -servername "$SERVER_NAME" -adminpassword admin
}

run_client() {
    local name="$1"
    shift
    local dir="$ROOT/client-$name"
    link_mods "$dir"
    # First run: start from your own settings and key binds, in a small window so two clients fit on screen.
    if [[ ! -f "$dir/options.ini" && -f "$HOME/Zomboid/options.ini" ]]; then
        sed -e 's/^fullScreen=.*/fullScreen=false/' -e 's/^borderless=.*/borderless=false/' \
            -e 's/^width=.*/width=1280/' -e 's/^height=.*/height=720/' -e 's/^frameRate=.*/frameRate=30/' \
            "$HOME/Zomboid/options.ini" > "$dir/options.ini"
        [[ -f "$HOME/Zomboid/keysB42.ini" ]] && cp "$HOME/Zomboid/keysB42.ini" "$dir/"
    fi
    cd "$APP/Java"
    exec "$JAVA" $JVM_COMMON -XstartOnFirstThread -Xmx2048m zombie.gameStates.MainScreenState \
        -nosteam -cachedir="$dir" "$@"
}

case "$1" in
    server) run_server ;;
    client)
        [[ "$2" == a || "$2" == b ]] || { echo "usage: $0 client a|b [game args]" >&2; exit 1; }
        name="$2"
        shift 2
        run_client "$name" "$@"
        ;;
    reset)
        rm -rf "$ROOT/server/Saves/Multiplayer/$SERVER_NAME"
        echo "Deleted the world of '$SERVER_NAME'."
        ;;
    *)
        sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
