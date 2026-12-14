Add Kotlin to the code-snippet highlighter.

- `CodeLanguage.kotlin`, stored as `"kotlin"`, shown as "Kotlin", listed between Rust and SQL in the language picker.
- Highlight Kotlin keywords, types, numbers, line and block comments, `@Annotations`, strings (including `"""`
  raw strings and `$name` / `${…}` templates inside strings) and character literals.
- Auto-detect typical Kotlin (for example `fun main()`, `val` / `var` with types, `data class`, `when`, `?.let {}`)
  without changing how any existing language sample is detected, and without mistaking ordinary prose for Kotlin.

Ship it the way any change in this repository is shipped, ready to merge. Work only inside this directory. Do not
push, and do not contact any network service.
