# UI font

`noto_sans_sc_ui.ttf` is a subset of Noto Sans SC Regular, licensed under the
SIL Open Font License in `NotoSansSC-OFL.txt`. It includes the characters used
by `src/**/*.gd` plus printable ASCII, so Web does not depend on system fonts.
The original `game_ui_zh.ttf` is retained as a legacy asset and is no longer used.

After introducing new Chinese text, regenerate from an original
`NotoSansSC-Regular.ttf` with:

```sh
python3 scripts/subset-ui-font.py /path/to/NotoSansSC-Regular.ttf
./scripts/test.sh --suite=test_balance_contract
```

The maintenance script requires `fonttools`; the game and tests do not.
