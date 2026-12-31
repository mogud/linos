#!/usr/bin/env bash
# Both the guest and GitHub Pages use the files in site/, with no build step.
set -euo pipefail
cd site
for file in mark.svg style.css index.html en.html; do
    test -s "$file" || { echo "Empty or missing: $file" >&2; exit 1; }
done
for page in index.html en.html; do
    grep -q 'href="style.css"' "$page"
    if grep -Ei '<script|<[^>]*src="(https?:)?//' "$page"; then
        echo "Unexpected script or external resource in $page" >&2
        exit 1
    fi
    for anchor in top compile shots system start; do
        [[ $(grep -Fc "id=\"$anchor\"" "$page") == 1 ]]
        grep -Fq "href=\"#$anchor\"" "$page"
    done
    while IFS='"' read -r _ link _; do
        case "$link" in
            https://*) continue ;;
            \#*) grep -Fq "id=\"${link#\#}\"" "$page" ;;
            *) test -s "$link" || { echo "$page: missing $link" >&2; exit 1; } ;;
        esac
    done < <(grep -Eo '(href|src)="[^"]+"' "$page")
    for name in desktop files browser; do
        grep -Fq "src=\"assets/$name.png\" width=\"1280\" height=\"800\"" "$page"
    done
done
grep -Fq 'href="en.html"' index.html
grep -Fq 'href="index.html"' en.html
for name in desktop files browser; do
    # PNG signature and IHDR (1280 x 800, big endian).
    expected=89504e470d0a1a0a0000000d494844520000050000000320
    actual=$(od -An -N24 -tx1 "assets/$name.png" | tr -d '[:space:]')
    [[ $actual == "$expected" ]] || { echo "Invalid screenshot: $name" >&2; exit 1; }
done
echo "SITE_OK: two languages, local links, section targets and 1280 x 800 screenshots"
