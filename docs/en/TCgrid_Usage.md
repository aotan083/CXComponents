# TCgrid User Manual

- Author: aotan083
- Date: 2026-12-02
- Version: 0.7

TCgrid is a grid for **viewing** data. It can **load, sort, filter, search, replace, copy and save**. The number of rows is limited only by memory (with around 1 million rows, each of these takes about one second). It has no function for selecting and editing cells. For editing rows (adding, correcting, deleting), use **TCeditGrid** (TCeditGrid_Usage.md), which inherits from TCgrid. Every function of TCgrid can also be used in TCeditGrid.
This manual has two parts.

- **Part 1: Learn by a demo**: using an address book as an example, it explains with code how to load, sort, filter, search, replace, color and save. Reading only this part is enough to start using it.
- **Part 2: Reference**: lists of properties, methods and events. Look things up here.

---

# Part 1: Learn by a demo (viewing an address book)

We build an application that loads an address book (item number, postal code, address, name, age, sex, occupation, workplace) from a CSV and lets you view, search and sort it. The finished form, with editing functions, is in `demo\Lazarus\tcEditGrid` (it uses TCeditGrid, but the parts explained here are the same as TCgrid). The sample data is `demo\Lazarus\tcEditGrid\data\sample.csv` (20 fictional entries).

## G1. Place the component and create the columns

1. Install the design-time package `cxgriddsgn` (see README.md for how to install it in Lazarus) and place **TCgrid** from the palette [cx/grid] on the form. Name it `Grid` and set `Align` to `alClient`.
2. Create the columns with `Columns` (the "..." button). In code, use `Grid.Columns.Add` (see the example under "When creating them in code" below).

| Column | Title.Caption | Width | Other settings |
|---|---|---|---|
| 1 | 項番 (Item no.) | 50 | `DataType = dtInteger` |
| 2 | 郵便番号 (Postal code) | 90 | |
| 3 | 住所 (Address) | 280 | |
| 4 | 氏名 (Name) | 110 | |
| 5 | 年齢 (Age) | 50 | `DataType = dtInteger` |
| 6 | 性別 (Sex) | 70 | `InputKind = ikComboBox`, `Items` = `男`, `女`, `その他` |
| 7 | 職業 (Occupation) | 100 | |
| 8 | 勤務地 (Workplace) | 170 | |

3. Set `ShowFilterRow` to `True` (a search row appears under the heading).

When creating them in code, write this.

```pascal
with TCgridColumn(Grid.Columns.Add) do
begin
  Title.Caption := '年齢';
  Width := 50;
  DataType := dtInteger;           // as a number: right-aligned, sorted by numeric order
end;
```

> **Mind the row and column numbers**: the "column" and "row" of `Grid.Cell[column, row]` are numbers **including the fixed rows and columns**. The row-number column is 0, so the item number is **1**, the postal code is **2**, and so on. For rows, the heading is 0 and the search row is 1, so the first row of data is **2**.
> If in doubt, use `Grid.DataCell[column, data row]`. The data row is the position in the data sequence, counted **from 0**, and does not change with sorting or filtering.
> ```pascal
> Grid.DataCell[4, 0].Value := '山田 太郎';     // name of the first data row
> Age := Grid.DataCell[5, 0].AsInteger;         // age of the first data row
> ```

## G2. Loading

```pascal
Grid.LoadFromCsv('data\sample.csv');          // the first line is skipped as the heading line
LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
```

- The CSV is UTF-8 (with or without BOM). If it is not UTF-8, it is read as Shift_JIS (CP932).
- If `Columns` has been created, the number of columns does not change. If not, the columns are created from the number of CSV items and the first line becomes the heading.
- Around 1 million rows take 1 to 2 seconds. If the file cannot be opened, an exception is raised and the grid does not change.
- To add rows one at a time, write it like this. When adding many, enclose it in `BeginUpdate` and `EndUpdate` (without them, sorting is redone at every addition and it becomes slow).
```pascal
Grid.BeginUpdate;
try
  R := Grid.AddDataRow;                       // adds an empty row at the end of the data. Returns the data row
  Grid.DataCell[4, R].Value := '山田 太郎';
  Grid.DataCell[5, R].AsInteger := 30;
finally
  Grid.EndUpdate;
end;
```

## G3. Sorting

**Click a heading.** It switches ▲ (ascending) → ▼ (descending) → none. Shift+click also specifies the second and later columns (for example "sort by sex, and within that by age").

- Age, dates and the like are ordered by numeric size ("100" does not come before "20"). Text such as names is in character code order.
- Empty cells always come last, in both ascending and descending order.

Sorting in code:

```pascal
Grid.SortBy(5, soDescending);                 // age (column 5), descending
Grid.SortBy(6, soAscending, True);            // True: add to the previous specification (sex → age)
Grid.ClearSort;                               // stop sorting (original order)
```

Sorting does not move the data. **Only the visible order** changes, so with around 1 million rows it finishes within 1 second.

## G4. Filtering (the search row)

Click a cell of the **search row** under the heading, type, and press Enter (or Tab): only the rows that meet the condition remain. If you type in several columns, only the rows that meet all of them remain. Clear the condition to restore.

| Column | How to type | Example |
|---|---|---|
| Address, name, etc. (text) | Characters to contain. `=` at the start for an exact match, `^` for a prefix match | `横浜`, `=佐藤 太郎` |
| Age (numeric) | `>=40`, `<30`, `30~39` (range) | `>=60` |
| Date | `>=2026/12/01`, `2026/12/01~2026/12/31` | |
| Sex (list) | Part of the displayed name | `女` |
| Text column, starting with `/` | **Regular expression** (case-insensitive) | `/^(佐藤\|鈴木)`, `/[0-9]{3}-[0-9]{4}` |

If a condition does not match the way of writing, the cell of that column turns red and no filtering is done.

The same can be done from code.

```pascal
Grid.FilterText[3] := '横浜';                 // only rows whose address (column 3) contains 横浜
Grid.FilterText[5] := '>=40';                 // age 40 or more (AND with the address condition)
Grid.ClearFilter;                             // clear all conditions
```

## G5. Searching (stepping through cells) and replacing

Moves, without filtering, one after another to the cells that contain the entered text.

```pascal
procedure TForm1.BtnFindClick(Sender: TObject);
begin
  if EdSearch.Text = '' then Exit;
  // search from the cell after the current one. If none, search again from the top
  if Grid.Find(EdSearch.Text, [], Grid.Col, Grid.Row) then Exit;
  if not Grid.Find(EdSearch.Text, [], Grid.FixedCols - 1, Grid.FixedRows - 1) then
    ShowMessage('見つかりませんでした。');
end;
```

- Next and previous are `Grid.FindNext` and `Grid.FindPrev`. To know only the number of matching cells, use `Grid.CountMatches('横浜', [])`.
- Specify `[foMatchCase]` to distinguish case, `[foWholeCell]` for a match of the whole cell, and `[foInDisplay]` to search by the displayed form (`2026/12/01`, `東京`).
- Replacing all at once:

```pascal
N := Grid.ReplaceAll('東京都', '東京', []);    // returns the number of replaced cells
ShowMessage(IntToStr(N) + ' か所を置換しました。');
```
In a numeric column, a cell is not replaced when the value after replacement is not valid as a number (`30` → `abc` is not done).

### Searching and replacing with regular expressions

Adding `foRegExp` to the options of `Find`, `CountMatches` and `ReplaceAll` makes the search text a regular expression. In the search row, put `/` at the start (G4).

For a detailed explanation of how to write regular expressions (character classes, repetition, parentheses and `$1`, lookahead and so on), see the explanation of TRegExpr, the regular expression component (the `RegExpr` unit of Lazarus): https://regex.sorokin.engineer/

```pascal
// move to a cell that starts with 佐藤 or 鈴木
Grid.Find('^(佐藤|鈴木)', [foRegExp], Grid.Col, Grid.Row);

// number of cells in the form of a postal code (123-4567)
N := Grid.CountMatches('^\d{3}-\d{4}$', [foRegExp]);

// make full-width and half-width spaces into one half-width space
Grid.ReplaceAll('[ 　]+', ' ', [foRegExp]);

// swap "family given" into "given family" ($1 and $2 are the contents of the parentheses)
Grid.ReplaceAll('^(\S+) (\S+)$', '$2 $1', [foRegExp, foCurrentColumn]);
```

- Japanese is also handled one character as one character (`[ぁ-ん]` is hiragana, `.` is one character).
- Case is not distinguished by default. Add `foMatchCase` to distinguish. Adding `foWholeCell` matches only whole cells.
- A wrong pattern raises an `ERegExpr` exception. When the user types it on screen, check first with `CgRegExprError(pattern)` (it returns an empty string if correct, otherwise the reason).
```pascal
Err := CgRegExprError(EdSearch.Text);
if Err <> '' then ShowMessage('正規表現が正しくありません：' + Err);
```
- **An empty cell does not match a regular expression.** To find empty cells, sort so that they gather at the end (empty values come last in both ascending and descending order).

## G6. Coloring

```pascal
Grid.Cell[3, 4].Color := clYellow;            // background of one cell (column 3, row 4)
Grid.Cell[3, 4].Font.Color := clRed;          // text color
Grid.Range[1, 2, 8, 5].Color := clSilver;     // a range
Grid.Selected.Font.Style := [fsBold];         // the currently selected range in bold
```
The color of a whole column is set by the column's `CellColor` and `FontColor`. The color follows the row (even after sorting, the row keeps its color).

**Changing the color by value** (example: red background for age 60 or more):

```pascal
procedure TForm1.GridGetCellStyle(Sender: TObject; ACol, ARow: Integer;
  var BackColor, FontColor: TColor; var FontStyle: TFontStyles);
begin
  if (ACol = 5) and (StrToIntDef(Grid.Cell[ACol, ARow].Value, 0) >= 60) then
    BackColor := $CCCCFF;
end;
```
Connect this procedure to the event `OnGetCellStyle`. It is called only for visible cells, so it does not get heavy even with many rows.

## G7. Selecting, copying, zooming

- Select a range by clicking, dragging or Shift+clicking cells. Click a **row number** to select a row, **Ctrl+click a heading** to select a column, and click the top-left corner to select everything.
- **Ctrl+C** puts the selected range on the clipboard, tab-separated (it can be pasted into Excel).
- **Ctrl+mouse wheel** zooms the grid in and out (the text, row height and column width change together). Ctrl+"+" and Ctrl+"-" also work, and **Ctrl+0** returns to the original size. From code, `Grid.ZoomPercent := 150;` (25 to 400, at run time only). To prevent its use, set `Grid.AllowZoom := False;`.

## G7-2. Fitting column widths, rearranging columns, hiding columns

Operations around the heading are available just by setting properties to True (all are False by default).

| Property | Operation that becomes available |
|---|---|
| `AllowAutoFit` | **Double-clicking** the border on the right of a column in the heading fits the width of that column to the width of its text |
| `AllowColMove` | **Drag** a heading to rearrange columns (a click without dragging still sorts, as before) |
| `ColumnMenu` | **Right-clicking** a heading shows a menu: "Fit column width", "Fit all column widths", and "Show/hide columns" (it opens with the column names listed; clearing a check hides the column; at the end "Show all columns") |
| `AutoFitOnLoad` | After loading a CSV, fits the widths of all columns automatically |

From code, use them like this.

```pascal
Grid.AutoFitCols;                  // fit the widths of all columns to their contents
Grid.AutoFitCol(3);                // only column 3 (the grid column number)
Grid.MoveCol(4, 2);                // move column 4 to the position of column 2 (the data moves with it)
Grid.Columns[2].Visible := False;  // hide the third column (Columns number)
Grid.ShowAllCols;                  // show all hidden columns
```

- The upper limit of the width is `AutoFitMaxWidth` (default 400). The rows measured are up to `AutoFitRows` (default 5000) rows from the top of the visible rows (so it finishes quickly even with many rows). If you fit after filtering, only the visible rows are measured.
- Rearranging columns works **only when Columns is used**. The data, the sort marks, the conditions of the search row and the cell colors move together with the column. **Do not write `Columns[i].Index` directly; use `MoveCol`** (the data would not move with it).
- Hidden columns are not subject to search, replace or counting. **A condition entered in the search row remains even if the column is hidden** (when rows are filtered by an invisible condition, use `ClearFilter`). Saving the CSV also writes hidden columns.
- In TCeditGrid, columns cannot be rearranged while a row is being edited (do it after commit or cancel).

## G8. Saving

```pascal
Grid.SaveToCsv('out.csv');                    // writes all rows, with heading, UTF-8 (with BOM)
Grid.SaveToCsv('out.csv', True, False, True); // only the rows now visible (as filtered and sorted)
Grid.SaveToCsv('out.csv', True, True);        // in the displayed form (2026/12/01, ¥1,200). For viewing in spreadsheet software
```

## G9. Frequently asked questions

**Q. `Cell[3, 1]` is not where I expected.**
Columns and rows are numbers including the fixed rows and columns (the note in G1). To point by data position, use `DataCell[column, data row]`.

**Q. After sorting, the contents of `Cell[3, 2]` changed.**
`Cell` points by screen position. Sorting and filtering bring a different row to the same position. To keep pointing at the same row, remember the row number with `RowIdOf(data row)` and look it up with `DataRowOfId`.

**Q. Numbers show as `######`.**
The column is too narrow. Numbers and dates are not cut off; when they do not fit, the cell is filled with `#`. Widen the column.

**Q. Long text is cut off.**
Change the column's `OverflowMode`. `omClip` (cut and show "…"; default), `omOverflow` (extend into the neighboring cell if it is empty), `omWrap` (wrap; the number of lines is `WrapLines`). Hovering the mouse over cut text shows the whole text.

**Q. I cannot find empty cells with a regular expression.**
An empty cell does not match a regular expression (a limitation of the component). Empty values gather at the end when sorted, so look for them there.

**Q. I want to correct values by typing.**
It is not possible in TCgrid. Use TCeditGrid (TCeditGrid_Usage.md).

**Q. Adding many rows is slow.**
Enclose it in `Grid.BeginUpdate;` and `Grid.EndUpdate;`. Loading a CSV does it together internally, so it is fast even without them.

**Q. How much memory is needed? Is there an upper limit on rows?**
All strings are held in memory, so the memory used is roughly proportional to the amount of data (rows × columns × characters). As much as memory allows can be handled (with 64 GB of memory, that much more). The upper limit of rows is the integer range (about 2.1 billion), and columns are fewer than 4096. The actual amount used varies with the number of characters in the data, so check with your real data.

---

# Part 2: Reference

From here on are lists and tables. Look things up when you need them.

## 1. Overview

A grid that is strong with large amounts of data. It can display, search, filter, sort, replace, load and save quickly. The numbers of rows and columns are limited only by memory.

| Item | Content |
|---|---|
| Class names | TCgrid (also TCgridColumn for column settings, TCgridCellStyle and TCgridCellStyles for cell settings) |
| Unit name | uCgrid.pas |
| Inherits from | TCustomDrawGrid |
| Palette | Palette [cx/grid] (packages cxgrid; at design time cxgriddsgn) |
| Environment | Windows 11, Lazarus 5.0 or later (4.8 and earlier are not supported), FPC 3.2.2 |
| Units used | uCedit |

- The data is held outside the grid (a sequence of rows). Sorting and filtering do not move the data; they only rebuild the sequence of visible rows.
- Values are held as the same "value-form strings" as TCedit (see the value form in the TCedit manual). They are formatted with the data type and format only when displayed.
- There is no input where text is typed in a cell (row input is the job of TCeditGrid).
- `goEditing`, `goRowSelect`, `goAlwaysShowEditor`, `goRowMoving` and `goColMoving` cannot be used (they are removed).

### 1.1 Row and column numbers
- **Screen row**: the row number of the grid. From `FixedRows` onward is the visible data.
- **Data row**: the position in the data sequence (from 0). It does not change with sorting or filtering.
- Column numbers are grid numbers including the fixed columns. To know which one of `Columns` it is, use `DataColOf(ACol)` (the data column number).
- `DataRowOf(ARow)`: screen row → data row (−1 if none). `GridRowOf(ADataRow)`: data row → screen row (−1 if not visible). `GridColOf(ADataCol)`: data column → grid column.

### 1.2 Fixed rows and columns
- Fixed rows: the first row is the heading, and when `ShowFilterRow` is True the second row is the search row. `FixedRows` automatically becomes 1 or 2.
- Fixed columns: the first column is the row number. Row numbers are counted from the position of the screen row (they change with filtering and sorting).

---

## 2. Column settings (TCgridColumn)

Settings of a column added to `Columns`. The properties of TGridColumn (`Title`, `Width`, `Visible`, `ReadOnly` and so on) can be used as they are.

| Property | Type | Default | Content |
|---|---|---|---|
| DataType | TCeDataType | dtText | Data type (same as TCedit) |
| Format | string | '' | Format (empty = default format of the data type) |
| CharKind, CharCase | | ckAny, ecNormal | Character kind and upper/lower case (used by TCeditGrid for input) |
| MinLength, MaxLength | Integer | 0 | Minimum and maximum number of characters (same) |
| IntDigits, DecDigits | Integer | 0 | Digits of the integer and decimal parts (same) |
| AutoAlignment | Boolean | True | When True, the alignment is the default of the data type |
| Alignment | TAlignment | | Alignment. Writing it sets AutoAlignment to False |
| InputKind | TCgInputKind | ikEdit | Kind of input. In TCgrid it is used only for "how to draw" (chapter 4) |
| Items | TStrings | empty | List of ikComboBox (one line is `value=display`. A line without `=` has the same value and display) |
| ListOnly | Boolean | False | With ikComboBox, does not allow entering anything not in the list (used by TCeditGrid) |
| RadioGroupBy | TCgRadioGroupBy | rgColumn | Range in which "only one is ON" for ikRadio (used by TCeditGrid) |
| Filter | string | '' | File types of ikFile (used by TCeditGrid) |
| DefaultValue | string | '' | Initial value when a row is added (used by TCeditGrid) |
| Required | Boolean | False | Does not allow empty at commit (used by TCeditGrid) |
| CellColor | TColor | clDefault | Background color (clDefault = the grid's color) |
| FontColor | TColor | clDefault | Text color |
| FontStyle | TFontStyles | [] | Text decoration |
| OverflowMode | TCgOverflowMode | omClip | How to handle text that does not fit the cell width (chapter 5) |
| WrapLines | Integer | 2 | Number of lines to wrap to with omWrap (1 or more) |
| Sortable | Boolean | True | Can be sorted by clicking the heading |
| Searchable | Boolean | True | Subject to search and replace |
| FieldName | string | empty | Name of the database field. TCgDBLink ties this column to the field (TCgDBLink_Usage.md 1.3). If empty, not tied |

- When `Columns` is not used, all `ColCount` columns have the default settings. Write the heading text with `Header[ACol].Value`.
- When columns are used, `ColCount` automatically becomes (fixed columns + number of displayed columns).

---

## 3. Cell settings and the window

### 3.1 How settings are decided
The settings of a cell are decided in the order **cell setting → column setting → default** (an item not specified uses the next).
- Even if the data type is changed in the cell setting, the value is not converted. If the value does not match, the value is displayed as is.
- Cell settings cannot be used for fixed cells (heading, search row, row number).

### 3.2 The window (ICgridCell)
```pascal
property Cell[ACol, ARow: Integer]: ICgridCell;                      // point by screen row
property DataCell[ACol, ADataRow: Integer]: ICgridCell;              // point by data row
property Range[ACol1, ARow1, ACol2, ARow2: Integer]: ICgridCell;     // range of screen rows
property Selected: ICgridCell;                                       // the currently selected range
property Header[ACol: Integer]: ICgridCell;                          // heading of a column
```
- A window is an interface that only remembers a position. It need not be freed. Do not keep it; use it on the spot. After sorting, or adding or deleting rows, it points to a different cell.
- Writing to a range or Selected writes to all cells in the range. Reading returns the value of the top-left cell.
- With a heading window, only `Value`, `Color`, `Font.Color`, `Font.Style` and `Alignment` can be used.

| Name | Type | Access | Content |
|---|---|---|---|
| Value | string | Read/write | Value-form string (no checking or conversion) |
| AsString | string | Read/write | String for display. Writing converts it; EConvertError if it cannot |
| AsInteger, AsFloat, AsCurrency, AsDateTime, AsBoolean | each type | Read/write | Conversion with the value form |
| AsColor | TColor | Read/write | Conversion with `#RRGGBB` |
| Text | string | Read | String for display (formatted; for a combo box, the displayed name) |
| SetText(const AText: string): Boolean | | | Writes in the form a person types. If it cannot be converted, nothing is written and False is returned |
| IsEmpty | Boolean | Read | Whether the value is empty |
| DataType, Format, Alignment | | Read/write | Returns the value decided in 3.1. Writing puts it in the cell setting |
| InputKind, Items, ListOnly | | Read/write | Same (Items is a multi-line string) |
| Color | TColor | Read/write | Background color |
| Font | ICgridCellFont | Read | `Font.Color`, `Font.Style` |
| ReadOnly | Boolean | Read/write | ReadOnly of the cell (used by TCeditGrid) |
| HasStyle | Boolean | Read | True if the cell has a setting |
| ClearStyle | | | Clears the cell setting (the value stays) |
| Clear | | | Makes the value empty |

- Writing a value does not raise `OnCellValueChange` (it is a write from the program).
- After writing, if `AutoResort` is True, sorting and filtering are redone.

### 3.3 The collection of cell settings (CellStyles)
- `TCgridCellStyles` (TCollection). Settings written through a window go here. Rows are pointed to by RowId, so even if you sort, filter, or insert or delete rows, the settings stay with the same row. When a row is deleted, its settings are deleted too.
- At design time, they can be pointed to by `Row` (position of the data row) and `Col` (data column number) and saved in the .lfm. They change to RowId after data has been put in.
- One setting per cell. The number of columns is fewer than 4096.

---

## 4. Kinds of input (InputKind) and how they are drawn

| InputKind | How it is drawn |
|---|---|
| ikRadio | A circle (filled when the value is `1`). No text is drawn |
| ikCheck | A check (when the value is `1`). No text is drawn |
| ikComboBox | The displayed name in the list (a value not in the list is shown as is) |
| ikColor | A color sample on the left, `#RRGGBB` on the right |
| ikDateRange, ikTimeRange, ikDateTimeRange | "Display of From ~ display of To" (the value is `From~To`; only one side is also allowed) |
| ikEdit, ikButton, ikFolder, ikFile, ikDate, ikTime, ikDateTime | According to the data type and format |

- `CgColorToStr(AColor)`, `CgStrToColor(AValue)`, `CgTryStrToColor(AValue, out AColor)`: conversion between `#RRGGBB` and TColor.

---

## 5. Display

### 5.1 Drawing order
Background color → `OnDrawCellBackground` → selection color → text. The string for display is made only for visible cells.

### 5.2 Background color
- Fixed background colors: the column's `CellColor`, `Cell[x, y].Color`, `Range[...].Color`.
- Background colors by value or condition: rewrite `BackColor`, `FontColor` and `FontStyle` in `OnGetCellStyle` (example: red if the value is 100 or more).
- Order of decision: cell setting → column setting → grid color → `OnGetCellStyle`. A selected cell takes the selection color.
- Bar charts, shapes and images are not functions of the grid. To draw them, draw on the passed `ACanvas` and `ARect` in `OnDrawCellBackground` (the background color has been filled, and the text is drawn afterwards. Setting `DefaultDraw` to False stops the text from being drawn).

### 5.3 When text overflows the cell (OverflowMode)
| OverflowMode | Behavior |
|---|---|
| omClip | Cuts at the cell width and adds "…" at the end |
| omOverflow | If the neighboring cell is empty, extends the text through that empty range (to the right for left-aligned, to the left for right-aligned). If not empty, cuts and adds "…" |
| omWrap | Wraps at the cell width, up to `WrapLines` lines. What does not fit is cut at the last line and "…" is added |

- Columns of number, date, time, date and time, and boolean (other than dtText and ikComboBox) are not cut. When they do not fit, the cell is filled with "#". They are not wrapped either.
- The picture of radio and check and the color sample are not cut.
- For text that is cut and cannot be seen, hovering the mouse shows the whole text as a hint (`ShowCellHint`, default True).

### 5.4 Row height
- By default it is a fixed height. When there is an omWrap column, the height of all rows is widened to the largest `WrapLines` lines among them.
- Setting `AutoRowHeight` to True makes each row as high as its number of wrapped lines. When the number of data rows exceeds `AutoRowHeightMaxRows` (default 10000), it is automatically disabled (fixed height).

### 5.5 Heading and row numbers
| Property | Type | Default | Content |
|---|---|---|---|
| ShowHeader | Boolean | True | Shows the heading row |
| ShowRowNumbers | Boolean | True | Shows the row-number column |
| ShowFilterRow | Boolean | False | Shows the search row (chapter 7) |
| HeaderHeight | Integer | 0 | Height of the heading row (0 = DefaultRowHeight) |
| RowNumberWidth | Integer | 0 | Width of the row-number column (0 = fitted to the number of digits) |

- Even when hidden, the row and column numbers do not change (the height and width become 0). While the heading is hidden, sorting and selecting by clicking the heading are not possible.
- Heading text is drawn as it is, without formatting by data type or format. The color and text of the heading are specified by `Title` of `Columns` at design time, and by `Columns[i].Title` or `Header[ACol]` at run time.

---

## 6. Row and column operations, and selection

### 6.1 Data rows
| Method | Content |
|---|---|
| `function AddDataRow: Integer` | Adds an empty row at the end of the data. Returns the position of the data row |
| `procedure InsertDataRow(ADataRow: Integer)` | Inserts one row at that position (it appears at that position on screen only when there is no sorting) |
| `procedure DeleteDataRow(ADataRow: Integer)` | Deletes one row |
| `procedure DeleteSelectedRows` | Deletes all selected rows |
| `function GetRow(ADataRow: Integer): TStringArray` | Gets the values of a row (value form) |
| `procedure SetRow(ADataRow: Integer; const AValues: TStringArray)` | Replaces the values of a row |
| `function RowIdOf(ADataRow: Integer): Int64` | RowId (a unique number in the order rows were created. Does not change with sorting, insertion or deletion, and is not reused) |
| `function DataRowOfId(AId: Int64): Integer` | RowId → data row (−1 if none) |
| `procedure Clear` | Deletes all data and cell settings |
| `procedure BeginUpdate`, `EndUpdate` | When changing many at once, makes sorting and redrawing happen once |
| `property DataRowCount: Integer` | Number of data rows (does not change with filtering) |

### 6.2 Columns
| Method | Content |
|---|---|
| `function AddCol: Integer` | Adds one column at the end |
| `procedure InsertCol(AIndex: Integer)` | Inserts one column at that position (puts an empty value in every data row) |
| `procedure DeleteCol(AIndex: Integer)` | Deletes one column (also deletes the values, cell settings, search-row condition and sort specification of that column) |
| `function MoveCol(AFromCol, AToCol: Integer): Boolean` | Moves a column to that position (the data, cell settings, sorting and search-row conditions go with it). False if there is no Columns, for fixed columns, or while editing |
| `procedure ShowAllCols` | Shows all hidden columns |
| `function AutoFitCol(ACol: Integer): Integer` | Fits the width of a column to its contents. Returns the width decided (−1 for fixed or hidden columns) |
| `procedure AutoFitCols` | Fits the widths of all columns that are not hidden to their contents |

### 6.3 Selection
| Operation | Range selected |
|---|---|
| Click, drag, Shift+click on non-fixed cells | A range of cells |
| Click a row number (a range by Shift+click, not by dragging) | All columns of that row |
| Ctrl+click a heading (a range by Ctrl+Shift+click) | All rows of that column |
| Click the top-left fixed cell, Ctrl+A | Everything |
| Shift+Space | The current row |
| Ctrl+Space | The current column |
| Ctrl+C | Puts the selected range on the clipboard, tab- and newline-separated (the value form if `CopyAsDisplay` is False, the display string if True) |

- Methods: `SelectRows(AFrom, ATo)`, `SelectCols(AFrom, ATo)`, `SelectCells(ACol1, ARow1, ACol2, ARow2)`, `SelectAllCells`, `function SelectionKind: TCgSelectionKind` (skCell, skRow, skCol, skAll).
- Pasting is not possible in TCgrid.

---

## 7. Search row, sorting, search and replace

### 7.1 Search row
Setting `ShowFilterRow` to True shows, under the heading, a row for typing a condition for each column. Click a cell and type; filtering happens at Enter, Tab or loss of focus (Tab goes to the next column, Esc cancels). Specifying `FilterDelay` (milliseconds, default 0) waits after typing before filtering.

| Data type | Condition | Example |
|---|---|---|
| dtText | Partial match (case-insensitive). `=` at the start for an exact match, `^` for a prefix match | `りん`, `=りんご` |
| Numeric types (dtInteger, dtFloat, dtCurrency, dtPercent) | `=`, `<>`, `<`, `<=`, `>`, `>=` and a number. `a~b` for a range | `>=100`, `10~20` |
| dtDate, dtTime, dtDateTime | Same (same way of writing as input) | `>=2026/12/01`, `2026/12/01~2026/12/31` |
| dtBoolean | `1`, `0` (or the display of the format) | `1` |
| Column of ikComboBox | Partial match of the displayed name in the list | `東` |

- When several columns have conditions, only the rows that meet all of them (AND) are shown.
- A condition that does not match the way of writing is invalid (no filtering), and the cell is shown in red.
- A row whose value is empty does not meet numeric, date and similar conditions.
- From the program: `FilterText[ACol]` (write or read the condition), `ClearFilter`. With `OnFilter`, rows that met the conditions can be hidden further.

### 7.2 Sorting
- Clicking a heading switches that column ascending → descending → none. Shift+click adds the second and later columns. ▲ and ▼ are drawn in the heading. Columns whose `Sortable` is False are not sorted.
- `SortBy(ACol, AOrder, AAppend = False)`, `ClearSort`, `Resort`, `SortOrder[ACol]`. `SortCaseSensitive` (default False) decides whether text sorting distinguishes case.
- Numbers, dates, times, date-times and booleans are ordered by value; text by UTF-8 character code (a combo box by the character order of its displayed name).
- Empty values come last in both ascending and descending order. Rows with the same value keep the original order (RowId order).
- When the data changes, sorting is redone automatically (`AutoResort`, default True. When False, it stays as is until `Resort` is called).

### 7.3 Search
| Method | Content |
|---|---|
| `function Find(const AText: string; AOptions: TCgFindOptions; AStartCol, AStartRow: Integer): Boolean` | Moves to the next matching cell among the visible rows |
| `function FindNext: Boolean`, `FindPrev: Boolean` | Searches next and previous with the previous condition |
| `function CountMatches(const AText: string; AOptions: TCgFindOptions): Int64` | Number of matching cells (does not move the screen) |

`TCgFindOption = (foMatchCase, foWholeCell, foInDisplay, foAllRows, foCurrentColumn, foRegExp)`
- The default is a partial match on the value-form string, case-insensitive, visible rows only, and all columns whose `Searchable` is True.
- foRegExp: treats the search text as a regular expression (G5).
- foInDisplay: searches the display string. foAllRows: also searches rows not visible because of filtering (it does not move to invisible rows and only raises `OnFound`). foCurrentColumn: the current column only.

### 7.4 Replace
`function ReplaceAll(const AFind, ARepl: string; AOptions: TCgFindOptions): Int64`: replaces all matching cells and returns the number of replaced cells.
- It works on the value-form string. Whether it is visible rows only or all rows is chosen with `foAllRows`. For an ikComboBox column, it works on the value (code).
- When the value after replacement is not valid as the data type of that column, that cell is not replaced.
- When the column of a replaced cell is a sort column or a column with a filter condition, sorting and filtering are redone just once after the replacement (`OnSorted` and `OnFiltered` are raised). When only other columns were replaced, the order of rows does not change and nothing is redone.
- It raises `OnReplaced` once, not `OnCellValueChange`.

---

## 8. CSV

- The character code is UTF-8, the separator is ",", the line break is CRLF. It follows the way of writing of RFC 4180. The target is the non-fixed columns; the row-number column is neither written nor read. Colors, formats, kinds of input and cell settings are not put in the CSV (values only).

### 8.1 SaveToCsv
`SaveToCsv(AFileName, AHeader = True, ADisplay = False, AViewOnly = False)`
- ADisplay = False: writes the value form (it returns to the original on loading). True: writes the display string (for viewing in spreadsheet software; a value rounded by the format does not return to its original fineness even if loaded).
- AViewOnly = True: writes the rows now visible, in the current sort order. False: writes all data rows in data order.
- A BOM is put at the start of the file.

### 8.2 LoadFromCsv
`LoadFromCsv(AFileName, AHeader = True)`
- If it is not valid UTF-8, it is read as CP932 (Shift_JIS).
- The cell settings (CellStyles) are cleared. The sort and filter specifications remain and are redone.
- If there is `Columns`, the number of columns does not change, and extra items are discarded. `Title.Caption` is not changed by the heading. If there is no `Columns`, columns are created with the number of items of the longest line.
- Each item is put in as is if it is valid as the value form of the column's data type; otherwise it is converted and put in only when conversion is possible (if not, it stays as text). For ikComboBox, an item that matches a displayed name is changed to the value (code).
- If the file cannot be opened, the exception is raised as it is and the grid does not change.

---

## 9. List of properties and events

### 9.1 Added properties
| Property | Type | Default | Content |
|---|---|---|---|
| Columns | TGridColumns | | Column settings (elements are TCgridColumn) |
| CellStyles | TCgridCellStyles | | Settings for each cell |
| ShowHeader, ShowRowNumbers, ShowFilterRow | Boolean | 5.5 | |
| HeaderHeight, RowNumberWidth | Integer | 0 | |
| SortCaseSensitive | Boolean | False | Distinguishes case in text sorting |
| AutoResort | Boolean | True | Redoes sorting when the data changes |
| FilterDelay | Integer | 0 | Wait (milliseconds) from typing in the search row to filtering |
| CopyAsDisplay | Boolean | False | Uses the display string for copying |
| AutoRowHeight, AutoRowHeightMaxRows | Boolean, Integer | False, 10000 | Automatic adjustment of row height |
| ShowCellHint | Boolean | True | Shows the whole text of cut cells as a hint |
| AllowZoom | Boolean | True | Allows zooming by Ctrl+wheel and Ctrl+"+" "-" |
| ZoomPercent | Integer | 100 | Zoom factor (%, 25 to 400). Run time only. Not saved |
| AllowColMove | Boolean | False | Allows rearranging columns by dragging the heading (when Columns is used) |
| AllowAutoFit | Boolean | False | Fits the column width by double-clicking the border on the right of a column |
| ColumnMenu | Boolean | False | Shows the column menu (automatic width adjustment, show/hide columns) on right-clicking a heading |
| AutoFitOnLoad | Boolean | False | After loading a CSV, fits the widths of all columns |
| AutoFitMaxWidth | Integer | 400 | Upper limit of automatic width adjustment (at 100%) |
| AutoFitRows | Integer | 5000 | Number of rows measured for automatic width adjustment (from the top of the visible rows. 0 = all) |
| DataRowCount | Integer | | Number of data rows (read only) |

### 9.2 Events
| Event | Content |
|---|---|
| `OnGetCellStyle(Sender; ACol, ARow: Integer; var BackColor, FontColor: TColor; var FontStyle: TFontStyles)` | Just before a cell is drawn. ACol and ARow are screen rows |
| `OnDrawCellBackground(Sender; ACol, ARow: Integer; ACanvas: TCanvas; ARect: TRect; var DefaultDraw: Boolean)` | After the background color is filled, before the text is drawn |
| `OnFilter(Sender; ADataRow: Integer; var Visible: Boolean)` | Hides, further, rows that remained by the search-row conditions |
| `OnFound(Sender; ADataRow, ACol: Integer)` | When a matching cell is found by a search |
| `OnReplaced(Sender; ACount: Int64)` | After ReplaceAll |
| `OnSorted`, `OnFiltered(Sender)` | After the visible rows have been rebuilt by sorting or filtering |

### 9.3 Standard properties and events you may use
Align, AlternateColor, Anchors, BorderSpacing, BorderStyle, Color, ColCount, Constraints, DefaultColWidth, DefaultRowHeight, Enabled, FixedColor, FixedCols, FixedRows, Flat, Font, GridLineColor, GridLineStyle, Options, ParentFont, PopupMenu, RangeSelectMode, ScrollBars, ShowHint, TabOrder, TabStop, TitleFont, Visible, OnClick, OnColRowMoved, OnContextPopup, OnDblClick, OnEnter, OnExit, OnHeaderClick, OnHeaderSized, OnKeyDown, OnKeyPress, OnKeyUp, OnMouseDown, OnMouseMove, OnMouseUp, OnMouseWheel, OnPrepareCanvas, OnSelection, OnSelectCell, OnTopleftChanged, OnUTF8KeyPress.
- Default of `Options`: `goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect, goColSizing, goSmoothScroll`.
- `RowCount` is not saved in the .lfm (it is decided by the number of data rows).


### 9.4 Methods used from components (for those who build components such as TCeditGrid and TCgDBLink)

Not used in ordinary applications. They are used when building another component on top of TCgrid.

| Name | Content |
|---|---|
| `AddChangeListener(AProc)`, `RemoveChangeListener(AProc)` | Registers and removes a procedure that receives data changes (`procedure(Sender; AKind: TCgChangeKind; ARowId: Int64) of object`). Adding the same one twice counts as one |
| `NotifyChange(AKind, ARowId)` | Tells the registered procedures about a change (called by a component that changes the data itself) |
| `TCgChangeKind` | `gcRowAdded` (a row was made; the values come in the following `gcRowChanged`), `gcRowChanged` (a value changed), `gcRowDeleted` (just before deletion; still readable), `gcCleared` (just before all rows are deleted) |
| `DataColCount` | Number of data columns |
| `ColumnOf(ADataCol)` | Returns the column setting (TCgridColumn) from a data column number |
| `CgValueAt(ADataRow, ADataCol)`, `CgSetValueAt(ADataRow, ADataCol, AValue)` | Reads and writes the value of a cell (data row and data column numbers) |
| `CgDisplayText(ADataRow, ADataCol)` | Display text of a cell (passed through the format) |
| `CgEffective(ADataRow, ADataCol)` | Returns the setting in effect for that cell (the result of the cell setting overriding the column setting) |
| `CgStyleFor(ADataRow, ADataCol, ACreate)`, `CgClearStyle(ADataRow, ADataCol)` | Returns the cell's setting (creates it if `ACreate` is True) and clears it |
---

## 10. Notes

- The upper limit of rows and columns is what memory allows (rows: the integer range = about 2.1 billion; columns: fewer than 4096). All strings are held in memory, so the memory used is roughly proportional to the amount of data.
- Sorting and filtering only rebuild the sequence of visible rows and do not move the data. Measured values (Windows 11) are as follows. The time is roughly proportional to the number of rows. With around 1 million rows, this is about how it behaves.
  - 1 million rows × 10 columns: sorting 0.2 to 0.6 s, filtering, search and replace 0.3 to 0.4 s, CSV load 1.6 s, save 0.3 s.
  - 1 million rows × 20 columns: sorting 0.2 to 0.6 s, filtering 0.3 s, search 0.7 s, replace 0.5 s, load 1.9 s, save 0.5 s.
  - 5 million rows × 10 columns: sorting 1.5 to 4.3 s, filtering 1.4 s, search 1.8 s, replace 1.6 s, load 8.2 s, save 1.5 s.
- Windows such as `Cell` and `Range` are not kept; use them on the spot.
- What is saved to the .lfm at design time is the column settings, cell settings and display properties. Data is not saved.
- TCgrid is a display-only component, so it does not accept Japanese input (IME). While TCgrid has focus, the IME is disabled, and typing Japanese does nothing (the conversion candidate window does not appear either). For input, use TCeditGrid.
