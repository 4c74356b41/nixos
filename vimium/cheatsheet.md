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

Hint labels use `p o i l k m ;`, so you only move your right hand.

## Limits
- `unmapAll` removes all default Vimium keys, including `j`/`k` scrolling and `i` insert mode. Scroll with native keys.
- Vimium's Escape is hardcoded (`lib/keyboard_utils.js`). To get a right-hand Escape, remap a key at the OS level (keyd, or XKB in Sway) so it sends `Escape`.
- Vimium does not show a persistent normal/insert mode indicator. The only styling hook is the link-hint CSS.
- Vimium does not run on `chrome://` pages, the Chrome Web Store, or the new-tab page.

## Apply in Helium
1. Open `helium://extensions` (or `chrome://extensions`) → Vimium → **Details** → **Extension options**.
2. Click **Import** and select `vimium/options.json`. This sets key mappings, hint characters, hint CSS, and the exclusion rules.
3. Reload any open tabs.

## Test
1. `o` on a page with links: hint labels appear, and clicking a label works.
2. `i` on a page with links: the link opens in a background tab.
3. `;`, type a URL, `Enter`: navigates. `'`: opens in new tab.
4. `p`: closes the current tab.
5. `k` / `l` on a page with history: back and forward work.
6. `[` / `]` with several tabs: switches tabs.
7. `Insert` on a page with a search box: cursor lands in the box, and typing works.
8. `/` then text, `Enter`, then `.` / `,`: finds next / previous match.
9. Arrows, PgUp/PgDn, Home/End still scroll.
