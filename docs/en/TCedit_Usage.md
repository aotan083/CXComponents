# TCedit User Manual

- Author: aotan083
- Date: 2026-11-27
- Version: 0.4

---

## 1. Overview

An input field where you can set the data type, the display format and input restrictions.

| Item | Content |
|---|---|
| Class name | TCedit |
| Unit name | uCedit.pas |
| Palette | Palette [cx/grid] (package cxgrid; at design time cxgriddsgn) |
| Environment | Windows 11, Lazarus 5.0 or later (4.8 and earlier are not supported), FPC 3.2.2 |

- Read and write the value with `Value`. Do not use `Text`.
- Without focus, the field shows the value formatted (e.g. `¥1,234`). With focus, it shows a form that is easy to edit (e.g. `1234`).
- Input is committed when Enter is pressed or when focus leaves the field. Esc cancels.
- To use it in place of TEdit, see chapter 10.

---

## 2. Data type (DataType)

| Data type | Content | Default format | Default alignment |
|---|---|---|---|
| dtText | Text | (none) | Left |
| dtInteger | Integer | `#,##0` | Right |
| dtFloat | Decimal | `#,##0.00` | Right |
| dtCurrency | Amount | `¥#,##0` | Right |
| dtPercent | Ratio | `0.0%` | Right |
| dtDate | Date | `yyyy/mm/dd` | Center |
| dtTime | Time | `hh:nn` | Center |
| dtDateTime | Date and time | `yyyy/mm/dd hh:nn` | Center |
| dtBoolean | True/false | `True;False` | Center |

- When `Format` is empty, the default format is used.
- While `AutoAlignment` is True, the alignment is also the default of the data type.

---

## 3. Writing the format (Format)

Set `Format` as a string. The format is used only for display; it does not change the text being edited or the value.

### 3.1 dtText
No format is used.

### 3.2 dtInteger, dtFloat, dtCurrency

| Symbol | Meaning |
|---|---|
| `0` | Digit always shown. Missing digits are filled with 0 |
| `#` | Digit shown only if present |
| `,` | Thousands separator |
| `.` | Decimal point. The number of `0`/`#` after it is the number of decimals (extra digits are rounded) |
| `;` | Separates `positive;negative` or `positive;negative;zero` |
| `'text'` or `"text"` | The enclosed text is shown as is |
| Symbols such as `¥` | Shown as is |

- When you write a negative section, `-` is not added automatically. Put it in the format if needed.
- A format containing `E` gives exponent notation. To show letters, always enclose them in `'` or `"`.

| Format | Value | Display |
|---|---|---|
| `#,##0` | `1234567` | `1,234,567` |
| `#,##0.00` | `1234.5` | `1,234.50` |
| `0.00` | `3.14159` | `3.14` |
| `000000` | `42` | `000042` |
| `¥#,##0` | `1234` | `¥1,234` |
| `#,##0"円"` | `1500` | `1,500円` |
| `#,##0;▲#,##0` | `-300` | `▲300` |
| `#,##0;▲#,##0;"-"` | `0` | `-` |

### 3.3 dtPercent
Written the same way as `dtFloat`. The value is shown multiplied by 100, with `%` at the end (one `%` is added whether or not you write `%` in the format).

| Format | Value | Display |
|---|---|---|
| `0.0%` | `0.1234` | `12.3%` |
| `0%` | `0.1234` | `12%` |
| `0.00%` | `1` | `100.00%` |

### 3.4 dtDate, dtTime, dtDateTime

| Symbol | Meaning | Example (2026-11-26 14:05:09) |
|---|---|---|
| `yyyy` | Year (4 digits) | `2026` |
| `yy` | Year (last 2 digits) | `26` |
| `m`, `mm` | Month (`mm` is 2 digits) | `11` |
| `mmm`, `mmmm` | Month name | `11月` |
| `d`, `dd` | Day (`dd` is 2 digits) | `26` |
| `ddd` | Day of week (short) | `木` |
| `dddd` | Day of week (long) | `木曜日` |
| `h`, `hh` | Hour (24-hour) | `14` |
| `n`, `nn` | Minute | `05` |
| `s`, `ss` | Second | `09` |
| `/` | Date separator | `/` |
| `:` | Time separator | `:` |
| `'text'` or `"text"` | The enclosed text is shown as is | — |
| Characters such as `年` | Shown as is | — |

- Write minutes as `nn`, not `mm` (`mm` is the month).
- Do not use time symbols for a date type, or date symbols for a time type.
- Month and day names are Japanese (fixed, independent of the OS locale).

| Format | Display |
|---|---|
| `yyyy/mm/dd` | `2026/11/26` |
| `yy/m/d` | `26/11/26` |
| `yyyy年m月d日` | `2026年11月26日` |
| `yyyy/mm/dd (ddd)` | `2026/11/26 (木)` |
| `hh:nn:ss` | `14:05:09` |
| `h:nn` | `14:05` |
| `yyyy/mm/dd hh:nn` | `2026/11/26 14:05` |

### 3.5 dtBoolean
Write it as `true text;false text`. Without `;`, the whole string is the true text and the false text is empty.

| Format | Value `1` | Value `0` |
|---|---|---|
| `True;False` | `True` | `False` |
| `はい;いいえ` | `はい` | `いいえ` |
| `○;` | `○` | (empty) |

### 3.6 When the format is wrong
The value is shown as is (no error is raised).

---

## 4. Input restrictions

Set them with properties separate from the format.

### 4.1 Character kind (CharKind; dtText only)

| Value | Characters allowed | IME |
|---|---|---|
| ckAny | All | Unchanged |
| ckAlpha | Half-width letters | Closed |
| ckDigit | Half-width digits | Closed |
| ckAlnum | Half-width letters and digits | Closed |
| ckHiragana | Full-width hiragana (including the long vowel mark and full-width space) | Hiragana |
| ckKatakana | Full-width katakana (including the long vowel mark and full-width space) | Full-width katakana |
| ckZenDigit | Full-width digits | Hiragana |

The IME is switched when the field receives focus and restored when it loses focus (Windows only). Even where the table says "Closed", the user can open the IME by hand, but characters that are not allowed cannot be entered.

### 4.2 Upper/lower case (CharCase)
`ecUpperCase` turns input into upper case, `ecLowerCase` into lower case.

### 4.3 Length (dtText only)
| Property | Content |
|---|---|
| MaxLength | Maximum number of characters. 0 = no limit |
| MinLength | Minimum number of characters. 0 = no limit. Checked on commit (not checked when the value is empty) |

For "exactly n characters", set both to the same number.

### 4.4 Number of digits
| Property | Applies to | Content |
|---|---|---|
| IntDigits | dtInteger, dtFloat, dtCurrency, dtPercent | Maximum digits of the integer part (max 15). 0 = no limit |
| DecDigits | dtFloat, dtCurrency, dtPercent | Maximum digits of the decimal part. 0 = no limit |

### 4.5 Characters allowed per data type

| Data type | Characters allowed |
|---|---|
| dtInteger | Digits, `-` |
| dtFloat, dtCurrency, dtPercent | Digits, `-`, `.` |
| dtDate | Digits, `/`, `-`, `.` |
| dtTime | Digits, `:` |
| dtDateTime | Digits, `/`, `-`, `.`, `:`, space |
| dtBoolean | `1`, `0`, space (space toggles) |

Characters entered by pasting etc. are checked on commit. Full-width digits and symbols are accepted after being converted to half-width.

### 4.6 When input cannot be committed
When the entered text does not match the data type or the input restrictions, the value is not changed and the display goes back. If you set `Accept := True` in `OnInvalidInput`, the entered text becomes the value as is.

---

## 5. Form of the value

`Value` is a string of the following form.

| Data type | Form | Example |
|---|---|---|
| dtText | As is | `abc` |
| dtInteger | Signed integer. No separators | `-1234` |
| dtFloat | Decimal point is ".". No separators | `1234.5` |
| dtCurrency | Decimal point is ".". No separators. Up to 4 decimals | `1234.5` |
| dtPercent | Ratio (1 = 100%) | `0.125` |
| dtDate | `yyyy-mm-dd` | `2026-11-26` |
| dtTime | `hh:nn:ss` | `14:50:00` |
| dtDateTime | `yyyy-mm-dd hh:nn:ss` | `2026-11-26 14:50:00` |
| dtBoolean | `1` or `0` | `1` |

- An empty string means "no value". It is treated as a valid value for every data type.
- Integers go up to ±999,999,999,999,999.
- A string written to `Value` is stored as is, without checking or converting. If it does not match the form, `IsValid` becomes False and the display shows the value as is.
- To convert while storing, use `AsString` (`'2026/11/26'`, `'1,234'` etc. are accepted).

---

## 6. Properties

### 6.1 Properties of TCedit

| Property | Type | Access | Default | Content |
|---|---|---|---|---|
| DataType | TCeDataType | Read/write | dtText | Data type. Changing it does not convert the value |
| Format | string | Read/write | '' | Display format (chapter 3). Empty = default of the data type |
| Value | string | Read/write | '' | Committed value (chapter 5) |
| CharKind | TCeCharKind | Read/write | ckAny | Character kind (4.1) |
| MinLength | Integer | Read/write | 0 | Minimum number of characters (4.3) |
| IntDigits | Integer | Read/write | 0 | Maximum digits of the integer part (4.4) |
| DecDigits | Integer | Read/write | 0 | Maximum digits of the decimal part (4.4) |
| AutoAlignment | Boolean | Read/write | True | When True, the alignment is the default of the data type. Writing Alignment sets it to False |
| DisplayText | string | Read | — | Text to display |
| EditText | string | Read | — | Text shown while editing |
| IsValid | Boolean | Read | — | Whether Value matches the data type |
| AsString | string | Read/write | — | Reading gives the display text. Writing converts to the value form and stores it. EConvertError when it cannot be converted |
| AsInteger | Int64 | Read/write | — | Read/write as an integer |
| AsFloat | Double | Read/write | — | Read/write as a decimal |
| AsCurrency | Currency | Read/write | — | Read/write as an amount |
| AsDateTime | TDateTime | Read/write | — | Read/write as date and time |
| AsBoolean | Boolean | Read/write | — | Read/write as true/false |

- When reading `AsXxx` with an empty value, the result is 0 (False for AsBoolean, empty for AsString). A value that cannot be converted raises EConvertError.
- Writing `AsXxx` does not change the data type.

### 6.2 Standard properties you may use

Shown in the Object Inspector:

| Property | Content |
|---|---|
| Alignment | Alignment (writing it sets AutoAlignment to False) |
| CharCase | Upper/lower case conversion (4.2) |
| MaxLength | Maximum number of characters (4.3) |
| ReadOnly | Read only |
| Font, ParentFont | Font |
| Color, ParentColor | Background color |
| BorderStyle | Border line |
| AutoSize | Fits the height to the font |
| PopupMenu | Right-click menu |
| ShowHint, ParentShowHint, Hint | Hint |
| Enabled, Visible, TabStop, TabOrder | Same as ordinary controls |
| Left, Top, Width, Height, Align, Anchors, BorderSpacing, Constraints | Size and position |

Used from code only (not shown in the Object Inspector):

| Property | Type | Access | Content |
|---|---|---|---|
| SelStart, SelLength | Integer | Read/write | Start and length of the selection (used while editing) |
| SelText | string | Read/write | Selected text (used while editing; inserted text is checked on commit) |
| CanUndo | Boolean | Read | Whether undo is possible |

---

## 7. Methods

| Method | Content |
|---|---|
| `function Commit: Boolean` | Commits the text being edited. True if committed; False if it could not and was reverted |
| `procedure Cancel` | Discards the text being edited and goes back to the edit text made from Value |

Standard methods you may use:

| Method | Content |
|---|---|
| `SelectAll` | Selects all text |
| `CopyToClipboard`, `CutToClipboard` | Copies or cuts the selected text |
| `PasteFromClipboard` | Pastes (pasted text is checked on commit) |
| `Undo` | Undoes the last edit |
| `SetFocus` | Moves focus to the field |

To empty the value, use `Value := ''`, not `Clear` (`Clear` only erases `Text`: without focus `Value` does not change, and with focus `Value` becomes empty when the input is committed).

---

## 8. Events

| Event | Type | When called |
|---|---|---|
| OnValueChange | TNotifyEvent | When Value changes by committing input. Not called when the program writes Value |
| OnInvalidInput | TCeInvalidInputEvent | On commit, when the entered text does not match. `Accept := True` makes the entered text the value as is (default False) |

Standard events you may use (shown in the Object Inspector):

| Event | When called |
|---|---|
| OnEnter | On receiving focus (after `Text` has become the edit text) |
| OnExit | On losing focus (after the input is committed and `Text` has become the display text) |
| OnKeyDown, OnKeyUp | When a key is pressed or released. For Enter and Esc, called after the commit or cancel |
| OnUTF8KeyPress | When a character is typed. For a rejected character, called with an empty `UTF8Key` |
| OnKeyPress | When a character is typed. Not called for a rejected character |

---

## 9. Public functions

Functions for using only the type conversion and display, without TCedit.

| Function | Content |
|---|---|
| `CeDefaultFormat(ADataType)` | Default format of the data type |
| `CeDefaultAlignment(ADataType)` | Default alignment of the data type |
| `CeIsValid(ADataType, AValue)` | Whether the value matches the data type |
| `CeDisplayText(ADataType, AFormat, AValue)` | Display text formatted with the format |
| `CeEditText(ADataType, AValue)` | Text in the editing form |
| `CeNormalizeInput(AText)` | Converts full-width to half-width and trims spaces |
| `CeParse(ADataType, AText, out AValue, AFormat)` | Converts entered text to the value form. True on success. `AFormat` (optional) is used with dtBoolean to accept the format's texts (such as `はい`) |
| `CeCheckDigits(AText, AIntDigits, ADecDigits)` | Checks the number of digits |
| `CeCharKindMatch(AKind, AText)` | Checks the character kind |
| `CeToInteger / CeToFloat / CeToCurrency / CeToDateTime / CeToBoolean` | Convert a value-form string to a number etc. |
| `CeFromInteger / CeFromFloat / CeFromCurrency / CeFromDateTime / CeFromBoolean` | Convert a number etc. to a value-form string |

---

## 10. Using it like TEdit

### 10.1 Settings
Leave `DataType` as dtText, `CharKind` as ckAny and `Format` empty (all of them are the values when placed), and the field accepts any input just like TEdit. No format is applied, and the allowed characters are the same as TEdit.

### 10.2 Differences from TEdit

| Item | TEdit | TCedit |
|---|---|---|
| Reading and writing the value | `Text` | `Value` (do not use `Text`) |
| Initial value (design time) | `Text` in the Object Inspector | `Value` in the Object Inspector (`Text` is not shown) |
| When the value changes | Every character typed | When committed (Enter, or focus leaves) |
| Event when the value changes | `OnChange` (every character) | `OnValueChange` (only when a commit changes the value) |
| Esc key | Does nothing | Discards the text being edited and goes back to the committed value |
| On receiving focus | Selects all if `AutoSelect` is True | Always selects all |
| Emptying the value | `Clear` or `Text := ''` | `Value := ''` |

- `Text` holds the uncommitted text being edited while focused, and the formatted display text otherwise. Writing `Text` does not put it into `Value` right away.
- To act on every character, use `OnKeyUp` (the text being edited can be read from `Text`).

### 10.3 Things in TEdit that are not used with TCedit

| Name | Reason / alternative |
|---|---|
| Text | Use `Value` (10.2) |
| OnChange | It is also called when TCedit rewrites `Text` as focus enters or leaves. Use `OnValueChange` instead |
| Clear | `Value` does not change right away (chapter 7). Use `Value := ''` instead |
| NumbersOnly | Overlaps with the input restrictions (`DataType`, `CharKind`). For digits only, use `CharKind := ckDigit` or a numeric data type |
| AutoSelect | All text is always selected on receiving focus |
| PasswordChar, EchoMode, TextHint, HideSelection, Modified, Options, Layout | Not shown in the Object Inspector (not used) |
| OnClick, OnDblClick, mouse events such as OnMouseDown, OnEditingDone, OnContextPopup | Not shown in the Object Inspector (not used) |
| Drag properties and events such as DragMode, DragCursor, OnDragDrop | Not shown in the Object Inspector (not used) |

### 10.4 Example

```pascal
// Leave it as placed (DataType = dtText) and use it as an ordinary input field
CEdit1.Value := 'Initial';           // instead of Edit1.Text := 'Initial';
S := CEdit1.Value;                   // instead of S := Edit1.Text;
CEdit1.Value := '';                  // instead of Edit1.Clear;

// Use OnValueChange instead of Edit1Change (OnChange)
procedure TForm1.CEdit1ValueChange(Sender: TObject);
begin
  Label1.Caption := CEdit1.Value;   // called on Enter or when focus leaves
end;
```

---

## 11. Examples

```pascal
// Amount (default format ¥#,##0)
EditPrice.DataType := dtCurrency;
EditPrice.AsCurrency := 1234;            // Display: ¥1,234

// Date (Japanese-style format)
EditDate.DataType := dtDate;
EditDate.Format   := 'yyyy年m月d日 (ddd)';
EditDate.AsString := '2026/11/26';       // Value: 2026-11-26  Display: 2026年11月26日 (木)

// Ratio
EditRate.DataType := dtPercent;
EditRate.Format   := '0.0%';
EditRate.AsFloat  := 0.125;              // Display: 12.5%

// Letters only, converted to upper case, up to 6 characters
EditCode.CharKind  := ckAlpha;
EditCode.CharCase  := ecUpperCase;
EditCode.MaxLength := 6;

// Postal code (digits only, exactly 7 characters; leading 0 kept)
EditZip.CharKind  := ckDigit;
EditZip.MinLength := 7;
EditZip.MaxLength := 7;

// Full-width katakana only
EditKana.CharKind := ckKatakana;

// Number with up to 5 integer digits and 2 decimals
EditQty.DataType  := dtFloat;
EditQty.IntDigits := 5;
EditQty.DecDigits := 2;

// True/false
EditFlag.DataType := dtBoolean;
EditFlag.Format   := 'Yes;No';
EditFlag.AsBoolean := True;              // Display: Yes

// Reading the value
var Total: Currency;
Total := EditPrice.AsCurrency;

// Handling input that does not match
procedure TForm1.EditPriceInvalidInput(Sender: TObject; const AText: string;
  var Accept: Boolean);
begin
  ShowMessage('Cannot read as an amount: ' + AText);
  Accept := False;
end;
```

---

## 12. IDE settings dialog

In the IDE (design time), you can set the data type, format, digits and input restrictions on one screen, and check the display and input on the spot.

### 12.1 How to open it
- Double-click a TCedit on the form.
- Choose "Format Settings..." from the right-click menu of the TCedit.
- Press [...] of `Format` in the Object Inspector (when exactly one TCedit is selected).

### 12.2 Items you can set

| Caption | Property | Usable data types |
|---|---|---|
| Data type | DataType | All |
| Format | Format | Other than dtText. Choose from the candidates for the data type or type it. Empty = default format |
| Integer digits | IntDigits | dtInteger, dtFloat, dtCurrency, dtPercent |
| Decimal digits | DecDigits | dtFloat, dtCurrency (up to 4), dtPercent |
| Character kind | CharKind | dtText |
| Case | CharCase | dtText |
| Min length, Max length | MinLength, MaxLength | dtText |
| Align by data type | AutoAlignment | All |
| Alignment | Alignment | All (when "Align by data type" is off) |

Unusable items are grayed out. 0 for digits and lengths means "no limit".

### 12.3 The checking area
- **Sample value**: write a value in input form (e.g. `1234`, `2026/11/26`) and **Display** shows it formatted with the current format. When it cannot be converted to a value, "(Cannot convert to a value)" is shown.
- **Try input**: a TCedit with the current settings. Type into it to check the digit and character-kind restrictions. When you commit with Enter, **Value** shows its `Value`.
- When the current `Value` does not match the selected data type, a red note is shown.

### 12.4 OK and Cancel
- OK puts the items you set into the properties of the TCedit. `Value` does not change.
- Cancel changes nothing.

### 12.5 Language of the dialog
- It is in Japanese on a Japanese Windows and in English otherwise.
- To show a language different from Windows, put the following `WebView2.ini` in the Lazarus folder (the same place as lazarus.exe). It works without it.

```ini
[CX]
Language=en
```
