# Interface translation

The app ships its own translations into the 16 languages the web offers in
Settings → Appearance. The code is in [lib/core/i18n/i18n.dart](../../lib/core/i18n/i18n.dart).

Every visible English string is its own key:

```dart
Text('Save changes'.tr)
Text('Deleted {count} items'.trf({'count': n}))
```

`assets/i18n/<code>.json` maps the English text to the translation. A string
with no entry shows in English, so untranslated work never breaks the app.

## Workflow

```
node tool/i18n/extract.mjs            # key list (tool/i18n/en.json) + how complete each language is
node tool/i18n/extract.mjs --missing  # tool/i18n/missing/<code>.json: English → "" for what is left
# fill those files in, then
node tool/i18n/extract.mjs --merge tool/i18n/missing
node tool/i18n/extract.mjs --check    # exit 1 if anything is missing or broken
```

The extractor also drops entries whose English text is no longer in the code.

For a whole language at once, numbered chunks are cheaper to translate than JSON:

```
node tool/i18n/chunks.mjs export de      # tool/i18n/work/de/in_NN.txt: id<TAB>English
# write out_NN.txt next to each: id<TAB>translation (keep \n escapes and {placeholders})
node tool/i18n/chunks.mjs import de      # merges into assets/i18n/de.json, reports problems
```

Then add the code to `translatedLanguageCodes` in `lib/core/i18n/i18n.dart` so the
picker offers it. `tool/i18n/work/` is scratch space.

## Rules for wrapping strings

- **Wrap only what a person reads:** labels, titles, buttons, hints, tooltips,
  semantics labels, snack bars, dialogs, empty states, error text written by
  the app. Do not wrap values sent to the server, map keys or values compared in
  logic, route paths, URLs, `debugPrint`/log text, CSS/HTML/JS sent to a page,
  AI prompts sent to the backend, file extensions, `ValueKey`s, or brand and
  product names on their own (Woxelo, Stripe, Google Analytics).
- **No `$` inside a translated literal.** Use placeholders:
  `'Hi $name'` → `'Hi {name}'.trf({'name': name})`. The extractor reports a
  `$` it finds.
- **Keep sentences whole.** Translators need the full sentence; `'Deleted ' + n
  + ' items'` becomes one `trf` string. Plurals become two whole strings:
  `n == 1 ? '1 item'.tr : '{n} items'.trf({'n': n})`.
- **Const data** (lists of labels, default parameter values) cannot call
  `.tr`. Mark the literal with `/*tr*/` so the extractor collects it, and
  translate where it is shown: `(/*tr*/ 'System', ...)` then `Text(label.tr)`.
- A string that is both a logic value and a label (a tab id that is also its
  title) keeps the English value; translate only where it is drawn.
- `.tr` turns off `const`: remove `const` from that widget and from parents
  whose const-ness depended on it. `flutter analyze` finds them.
- Text from the server (names, template copy, API error messages) is not
  translated. Legal documents' body text (terms, privacy policy) stays English.
