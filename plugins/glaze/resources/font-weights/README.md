# Other weights of the default fonts

Shipped with an app only when the glaze plugin's define `glaze_font_weights` is
set (see the plugin's `ceramic.yml` and README.md). The plugin then loads them
with the default assets and adds them to the default text system, right after
the regular weights of `assets/glaze/fonts`. Without the define, a text asked
in medium, semibold or bold is drawn with the regular weight.

- `assets/glaze/fonts/Inter-Medium.ttf.bin`, `Inter-SemiBold.ttf.bin` and
  `Inter-Bold.ttf.bin`: Inter 4.1, unmodified copies of the static TrueType
  files of the release archive of <https://github.com/rsms/inter>.
- `assets/glaze/fonts/JetBrainsMono-Bold.ttf.bin`: JetBrains Mono 2.304,
  unmodified copy of the static TrueType file of the release archive of
  <https://github.com/JetBrains/JetBrainsMono>.

The files are renamed with a `.bin` suffix so that Ceramic treats them as
binary assets.

SHA-256:

- `Inter-Medium.ttf.bin`: `97ad806f526e41546d46365bb3a393145f75b7b1568913db74549ad8b8dba872`
- `Inter-SemiBold.ttf.bin`: `78a843fade9d4612a5567302fb595b56976eb5fcebf4fea5a5912d638bafcde3`
- `Inter-Bold.ttf.bin`: `288316099b1e0a47a4716d159098005eef7c0066921f34e3200393dbdb01947f`
- `JetBrainsMono-Bold.ttf.bin`: `5590990c82e097397517f275f430af4546e1c45cff408bde4255dad142479dcb`

License: both families are under the SIL Open Font License 1.1, the same as
their regular weights (`assets/glaze/fonts/OFL-Inter.txt` and
`assets/glaze/fonts/OFL-JetBrainsMono.txt` of the plugin, shipped with every
app).
