# Vimium cheat sheet (single keys, no modifiers)

| Key | Action |
|---|---|
| `o` | Click link/button (hint labels appear) |
| `i` | Open link in background tab (hint labels) |
| `;` | Open URL / search / history / bookmarks (current tab) |
| `'` | Same, in new tab |
| `p` | Close current tab |
| `m` | Focus top-level page (out of iframes) |
| `k` / `l` | Back / forward |
| `[` / `]` | Previous / next tab |
| `Insert` | Focus text field on page (press again for next field) |
| `/` then text, `Enter` | Find on page |
| `.` / `,` | Next / previous find match |
| `Esc` | Leave text field / cancel hints (hardcoded, cannot be remapped in Vimium) |
| Arrows, PgUp/PgDn, Home/End | Native scrolling (untouched) |

Hint labels use `j k l u i o p n m`, so you only move your right hand.

## Limits
- `unmapAll` removes all default Vimium keys, including `j`/`k` scrolling and `i` insert mode. Scroll with native keys.
- Vimium's Escape is hardcoded (`lib/keyboard_utils.js`). To get a right-hand Escape, remap a key at the OS level (keyd, or XKB in Sway) so it sends `Escape`.
- Vimium does not show a persistent normal/insert mode indicator. The only styling hook is the link-hint CSS.
- Vimium does not run on `chrome://` pages, the Chrome Web Store, or the new-tab page.
- The `<insert>` name is the expected key syntax. Confirm it with the test below.

## Apply in Helium
1. Open `helium://extensions` (or `chrome://extensions`) → Vimium → **Details** → **Extension options**.
2. Click **Import** and select `vimium-options.json`. This sets key mappings, hint characters, hint CSS and the existing exclusion rules.
3. Reload any open tabs.

## Test
1. `u` on a page with links: hint labels appear, and clicking a label works.
2. `i` on a page with links: the link opens in a background tab.
3. `o`, type a URL, `Enter`: navigates. `p`: opens in new tab.
4. `m`: tab list appears; pick one.
5. `h` / `l` on a page with history: back and forward work.
6. `j` / `k` with several tabs: switches tabs.
7. `Insert` on a page with a search box: cursor lands in the box, and typing works.
8. Arrows, PgUp/PgDn, Home/End still scroll.
