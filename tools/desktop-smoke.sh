#!/usr/bin/env bash
# Sourced by qemu.sh. All inputs go through QMP, never through guest test hooks.
# The temporary disk starts with the example from the repository.
desktop_smoke() {
    local compiler=$1 phase=$2 out=build/smoke home=index.html
    if [[ $phase == reboot ]]; then out+=/reboot; fi
    mkdir -p "$out"
    local log=$out/serial.log
    : > "$log"
    : > "$out/qmp.log"
    smoke_expect() {
        local marker=$1 count=${2:-1} i
        for ((i=0; i<400; i++)); do
            if [[ $(grep -Fc -- "$marker" "$log" || true) -ge $count ]]; then return 0; fi
            if grep -qE 'PANIC|STUDIO_ERROR|LINOS_SELF_TEST_FAIL' "$log"; then break; fi
            sleep .1
        done
        echo "Missing guest event: $marker ($count)" >&2
        tail -30 "$log" >&2
        exit 1
    }
    smoke_keys() {
        local key
        for key in "$@"; do
            printf '{"execute":"human-monitor-command","arguments":{"command-line":"sendkey %s 46"}}\n' "$key"
            sleep .14
        done
    }
    smoke_shot() {
        sleep .45
        printf '{"execute":"screendump","arguments":{"filename":"%s/%s.png","format":"png"}}\n' "$out" "$1"
        sleep .2
    }
    smoke_click() {
        # Absolute VMMouse input for the 1280 x 800 GOP mode.
        printf '{"execute":"input-send-event","arguments":{"events":[{"type":"abs","data":{"axis":"x","value":%d}},{"type":"abs","data":{"axis":"y","value":%d}}]}}\n' "$(( $1*32767/1279 ))" "$(( $2*32767/799 ))"
        sleep .15
        echo '{"execute":"input-send-event","arguments":{"events":[{"type":"btn","data":{"button":"left","down":true}}]}}'
        sleep .12
        echo '{"execute":"input-send-event","arguments":{"events":[{"type":"btn","data":{"button":"left","down":false}}]}}'
        sleep .22
    }
    (
        trap 'echo "{\"execute\":\"quit\"}"' EXIT
        echo '{"execute":"qmp_capabilities"}'
        smoke_expect 'STUDIO_READY /work/hello_self/src/main.lin'
        smoke_expect 'GOP: 1280x800'
        if [[ $phase == reboot ]]; then
            if [[ $compiler == yes ]]; then
                smoke_keys f5
                smoke_expect 'STUDIO_RUN_EXIT 0'
                smoke_expect 'Hello, LinOS!!'
                smoke_shot restored
            fi
            smoke_keys f1 c a t spc slash w o r k slash h e l l o shift-minus s e l f slash s r c slash m a i n dot l i n ret
            smoke_expect 'Println("Hello, LinOS!!")'
            smoke_keys l s spc slash w o r k slash d o w n l o a d s ret
            smoke_expect '.html  ('
            smoke_shot persisted
            # Verify QEMU observed a real guest shutdown. A serial message alone
            # cannot distinguish a working PM1 port from an ignored I/O write.
            smoke_keys f2 up ret down down ret
            smoke_expect 'LINOS_SHUTDOWN'
            for ((i=0; i<40; i++)); do
                if grep -qF '"guest-shutdown"' "$out/qmp.log"; then
                    trap - EXIT
                    exit 0
                fi
                sleep .1
            done
            echo 'QEMU did not receive a guest shutdown.' >&2
            exit 1
        fi
        smoke_keys down end left left shift-1
        if [[ $compiler == yes ]]; then
            smoke_keys f5
            smoke_expect 'STUDIO_RUN_EXIT 0'
            smoke_expect 'Hello, LinOS!!'
            smoke_shot editor
            smoke_keys ctrl-home x f5
            smoke_expect 'STUDIO_BUILD_FAILED /work/hello_self/src/main.lin:1:1:'
            smoke_shot error
            smoke_keys ctrl-z ctrl-s
            smoke_expect 'STUDIO_SAVED /work/hello_self/src/main.lin' 3
            [[ $(grep -Fc STUDIO_RUN_EXIT "$log") -eq 1 ]] || exit 1
            # Stop a program that never calls the kernel, then restore the source.
            smoke_keys ctrl-home down home shift-end ctrl-x spc spc spc spc f o r spc t r u e spc shift-bracket_left shift-bracket_right f5
            smoke_expect 'STUDIO_RUN_START ' 2
            smoke_keys f1 p w d ret
            smoke_shot multitask
            smoke_keys alt-m esc
            smoke_expect 'STUDIO_STOPPED'
            smoke_shot stopped
            smoke_keys home shift-end ctrl-v ctrl-s
            smoke_expect 'STUDIO_SAVED /work/hello_self/src/main.lin' 5
        else
            smoke_keys ctrl-s f5
            smoke_expect 'STUDIO_SAVED /work/hello_self/src/main.lin'
            smoke_expect 'STUDIO_RUN_ERROR'
            echo 'No compiler in image, checked missing compiler message.' >&2
            smoke_shot editor
        fi
        smoke_keys f1 b r o w s e r ret
        smoke_expect 'BROWSER_PAGE_RENDERED file:///site/'
        if grep -qF 'BROWSER_PAGE_RENDERED file:///site/en.html' "$log"; then
            home=en.html
        fi
        smoke_expect "BROWSER_PAGE_RENDERED file:///site/$home"
        smoke_expect 'BROWSER_LAYOUT 200 3 images 5 anchors'
        smoke_expect 'BROWSER_CSS_OK file:///site/style.css'
        for shot in desktop files browser; do
            smoke_expect "BROWSER_IMG_OK 1280x800 file:///site/assets/$shot.png"
        done
        smoke_shot browser
        if [[ $home == en.html ]] || grep -qF 'BROWSER_FONT_FALLBACK' "$log"; then
            smoke_keys ctrl-l shift-3 s t a r t ret
        else
            smoke_click 243 616
        fi
        smoke_expect "BROWSER_ANCHOR file:///site/$home#start"
        smoke_shot start
        smoke_keys alt-left
        sleep .3
        if [[ $home == en.html ]] || grep -qF 'BROWSER_FONT_FALLBACK' "$log"; then
            smoke_keys ctrl-l shift-3 c o m p i l e ret
        else
            smoke_click 386 616
        fi
        smoke_expect "BROWSER_ANCHOR file:///site/$home#compile"
        smoke_shot compile
        smoke_keys ctrl-s
        smoke_expect "BROWSER_SAVED /work/downloads/$home"
        smoke_keys f1 l s spc slash w o r k slash d o w n l o a d s ret
        smoke_expect "$home  ("
        smoke_shot terminal
        smoke_keys alt-m ctrl-q
        smoke_expect 'DESKTOP_EXIT pid='
        smoke_keys f1 f i l e s ret
        smoke_expect 'STUDIO_FILES /work'
        smoke_shot files
        smoke_keys ctrl-comma ret esc
        smoke_shot light
        smoke_keys f2 up up ret down down ret
        smoke_expect 'LINOS_RESTART'
        smoke_expect 'STUDIO_READY /work/hello_self/src/main.lin' 2
        grep -qF '"guest-reset"' "$out/qmp.log"
        smoke_shot restarted
    ) | timeout 160s "${qemu[@]}" -display none -monitor none -qmp stdio -serial "file:$log" > "$out/qmp.log"
    if grep -E '"error"|invalid parameter|unknown key' "$out/qmp.log"; then return 1; fi
    if grep -E 'PANIC|STUDIO_ERROR|USER_FAULT' "$log"; then return 1; fi
    echo "LINOS_DESKTOP_SMOKE_PASS $phase (screenshots and serial log in $out)"
}
