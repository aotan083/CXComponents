# TCeditGrid User Manual

- Author: aotan083
- Date: 2026-12-02
- Version: 0.5

TCeditGrid is a grid with **row editing (adding, correcting, deleting, pasting)** added.
This manual has two parts.

- **Part 1: Learn by a demo**: using an address-book demo application as an example, it explains with code how to load, add, search, correct, delete and store. Reading only this part is enough to start using it.
- **Part 2: Reference**: lists of properties, methods and events. Look things up here.

---

# Part 1: Learn by a demo (address book)

## D0. What you will build

The demo is in `demo\Lazarus\tcEditGrid` (open `tcEditGrid.lpi` in Lazarus and run it). It loads `data\sample.csv` (a fictional address book of 20 entries) at startup.

The screen has buttons (Load, Add, Edit, Delete, Store) and a search box at the top, and the grid (TCeditGrid) below. Under the heading of the grid there is a search row.

The items are item number, postal code, address, name, age, sex, occupation and workplace. Six things can be done.

| What you want to do | Operation | Code (D2 to D7) |
|---|---|---|
| 1 Load | [Load] button | `Grid.LoadFromCsv(file name)` |
| 2 Add | [Add] button, Insert key | `Grid.BeginAdd` |
| 3 Search | Type in the search row / [Find next] | `Grid.FilterText[column] := …`, `Grid.Find(…)` |
| 4 Correct | Select a row and press F2, Enter or double-click; [Edit] | `Grid.BeginEdit` |
| 5 Delete | Select a row and press the Delete key; [Delete] | `Grid.DeleteSelectedRows` |
| 6 Store | [Store] button | `Grid.SaveToCsv(file name)` |

---

## D1. Preparation: place the component and create the columns

1. Install the design-time package `cxgriddsgn` (see README.md for how to install it in Lazarus) and place **TCeditGrid** from the palette [cx/grid] on the form. Name it `Grid` and set `Align` to `alClient`.
2. Open `Columns` in the Object Inspector (the "..." button) and create 8 columns (in code, use `Grid.Columns.Add`; same as the example of G1 in `TCgrid_Usage.md`). The column settings are as follows.

| Column | Title.Caption | Width | Other settings |
|---|---|---|---|
| 1 | 項番 (Item no.) | 50 | `DataType = dtInteger`, `ReadOnly = True` (numbered automatically, so the user cannot type) |
| 2 | 郵便番号 (Postal code) | 90 | `MaxLength = 8` |
| 3 | 住所 (Address) | 280 | |
| 4 | 氏名 (Name) | 110 | `Required = True` (cannot be empty) |
| 5 | 年齢 (Age) | 50 | `DataType = dtInteger` |
| 6 | 性別 (Sex) | 70 | `InputKind = ikComboBox`, `ListOnly = True`, `Items` = `男`, `女`, `その他` |
| 7 | 職業 (Occupation) | 100 | `InputKind = ikComboBox`, `Items` = `会社員`, `公務員`, `自営業`, `学生`, `主婦・主夫`, `その他` (an occupation not in the list can also be typed) |
| 8 | 勤務地 (Workplace) | 170 | |

3. Set `ShowFilterRow` of `Grid` to `True` (a search row appears under the heading).

**When creating the columns in code**, write this (it gives the same result as creating them in the `Columns` editor).

```pascal
procedure TForm1.FormCreate(Sender: TObject);

  function AddColumn(const ATitle: string; AWidth: Integer;
    ADataType: TCeDataType = dtText): TCgridColumn;
  begin
    Result := TCgridColumn(Grid.Columns.Add);
    Result.Title.Caption := ATitle;
    Result.Width := AWidth;
    Result.DataType := ADataType;
  end;

begin
  AddColumn('項番', 50, dtInteger).ReadOnly := True;
  AddColumn('郵便番号', 90).MaxLength := 8;
  AddColumn('住所', 280);
  AddColumn('氏名', 110).Required := True;
  AddColumn('年齢', 50, dtInteger);
  with AddColumn('性別', 70) do
  begin
    InputKind := ikComboBox;
    ListOnly := True;
    Items.CommaText := '男,女,その他';
  end;
  with AddColumn('職業', 100) do
  begin
    InputKind := ikComboBox;
    Items.CommaText := '会社員,公務員,自営業,学生,"主婦",その他';
  end;
  AddColumn('勤務地', 170);
  Grid.ShowFilterRow := True;
end;
```

> **Mind the row and column numbers**: the "column" and "row" of `Grid.Cell[column, row]` are numbers **including the fixed rows and columns**. The first column (the row-number column) is 0, so the item number is **1**, the postal code is **2**, and so on. For rows too, the heading is 0 and the search row is 1, so the first row of data is **2**.
> If in doubt, use `Grid.DataCell[column, data row]`. The data row is the position in the data sequence, counted **from 0**, and does not change with sorting or filtering. (The column number is the same.)
> ```pascal
> Grid.DataCell[5, 0].Value := '30';        // set the age (column 5) of the first data row to 30
> N := Grid.DataCell[4, 0].Value;           // the name of the first data row
> ```

---

## D2. Loading

```pascal
procedure TForm1.LoadFile(const AFileName: string);
begin
  Grid.LoadFromCsv(AFileName);        // the first line is skipped as the heading line
  FFileName := AFileName;
  LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
end;

procedure TForm1.BtnLoadClick(Sender: TObject);
begin
  if OpenDialog1.Execute then LoadFile(OpenDialog1.FileName);
end;
```

- The CSV is UTF-8 (with or without BOM). If it is not UTF-8, it is read as Shift_JIS (CP932).
- If `Columns` has been created, the number of columns does not change (extra CSV items are discarded). The heading (first line) does not change the column headings.
- Around 1 million rows load in 1 to 2 seconds. If the file cannot be opened, an exception is raised and the grid does not change.

---

## D3. Adding

Press the [Add] button, or press the **Insert key** on the grid. A yellow row being entered appears at the bottom.

```pascal
procedure TForm1.BtnAddClick(Sender: TObject);
begin
  if Grid.BeginAdd then                              // shows a new row being entered
    Grid.EditValue[1] := IntToStr(NextNo);           // the item number is numbered automatically
end;

function TForm1.NextNo: Integer;                     // current maximum item number + 1
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Grid.DataRowCount - 1 do
    if Grid.DataCell[1, I].AsInteger > Result then Result := Grid.DataCell[1, I].AsInteger;
  Inc(Result);
end;
```

How to enter:

| Key | Behavior |
|---|---|
| Tab, Shift+Tab | To the next or previous cell |
| **Enter** | **Commits this row** (it is added to the grid) |
| **Esc** | **Cancels** (nothing changes) |
| The ▼ button, F4 | Opens the list of sex or occupation |

- Until it is committed, the data of the grid does not change.
- If "name" is left empty, it cannot be committed (a `Required` column). A value that does not match the type (such as "abc" for age) also cannot be committed.

### Checking by yourself before the commit (OnValidateRow)

The postal code should be only digits and hyphens, and the age 0 to 150. Write this in the `OnValidateRow` event.

```pascal
procedure TForm1.GridValidateRow(Sender: TObject; ADataRow: Integer; AIsNew: Boolean;
  const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer);
var
  Age, I: Integer;
begin
  // AValues[0] is the item number, AValues[1] is the postal code ... (in data column order, from 0)
  for I := 1 to Length(AValues[1]) do
    if not (AValues[1][I] in ['0'..'9', '-']) then
    begin
      ShowMessage('郵便番号は、数字とハイフンで入力してください。');
      Ok := False;          // stop the commit, and
      ErrCol := 2;          // go back to the postal code cell (grid column 2)
      Exit;
    end;
  if AValues[4] <> '' then
  begin
    Age := StrToIntDef(AValues[4], -1);
    if (Age < 0) or (Age > 150) then
    begin
      ShowMessage('年齢は、0〜150 で入力してください。');
      Ok := False;
      ErrCol := 5;
    end;
  end;
end;
```

To do something after the commit (for both adding and correcting), use `OnCommitted` (the demo uses it to update the count display).

---

## D4. Searching

There are two ways to search.

**① Filter with the search row** (the row under the heading)
Click a cell of the search row, type, and press Enter (or Tab): only the rows that meet the condition remain. If you type in several columns, only the rows that meet all of them remain. Clear the condition to restore.

| Column | How to type | Example |
|---|---|---|
| Address, name, etc. (text) | Characters to contain. `=` at the start for an exact match, `^` for a prefix match | `横浜`, `=佐藤 太郎` |
| Age (numeric) | `>=40`, `<30`, `30~39` (range) | `>=60` |
| Sex (list) | Part of the displayed name | `女` |

The same can be done from code.

```pascal
Grid.FilterText[3] := '横浜';         // only rows whose address (column 3) contains 横浜
Grid.FilterText[5] := '>=40';         // age 40 or more (AND with the address condition)
Grid.ClearFilter;                     // clear all conditions
```

**② Step through the cells with "Find next"** (no filtering)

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

- To sort, **click a heading** (▲ ascending → ▼ descending → none). Shift+click also specifies the second and later columns. Age is ordered by numeric size, and name by character order. Empty cells come last in both ascending and descending order.
- To replace all at once: `Grid.ReplaceAll('東京都', '東京', [])` (returns the number of replaced cells).

---

## D5. Correcting

Select the row you want to correct and press any of **F2**, **Enter** or **double-click** (or the [Edit] button), and that row becomes a row being entered. It works the same as adding (Tab to move, Enter to commit, Esc to cancel).

```pascal
procedure TForm1.BtnEditClick(Sender: TObject);
begin
  Grid.BeginEdit;                     // start editing the current row
end;
```

- If you click another row during editing, it **commits and moves** (if it cannot commit, it does not move). To make it "cancel and move" or "do not move", change `LeaveRowAction`.
- The item-number column is `ReadOnly`, so it stays gray and cannot be typed in.

---

## D6. Deleting

Click a row number to select a row (Shift+click for several rows), then press the **Delete key** or the [Delete] button.

```pascal
procedure TForm1.BtnDeleteClick(Sender: TObject);
begin
  Grid.DeleteSelectedRows;            // delete the selected rows
  LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
end;

procedure TForm1.GridBeforeDelete(Sender: TObject; ACount: Integer; var Allow: Boolean);
begin
  Allow := MessageDlg('削除', IntToStr(ACount) + ' 件を削除します。よろしいですか？',
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;       // confirm, and if "No", do not delete
end;
```

---

## D7. Storing

```pascal
procedure TForm1.BtnSaveClick(Sender: TObject);
begin
  if Grid.Editing then Grid.CommitEdit;     // if a row is being edited, commit it first
  if Grid.Editing then Exit;                // if it could not be committed, do not store
  if SaveDialog1.Execute then
    Grid.SaveToCsv(SaveDialog1.FileName);   // store all rows in data order
end;
```

- It writes a UTF-8 (with BOM) CSV including the heading. It can be opened in Excel as it is.
- To store only the rows now visible after filtering, in the visible order, use `Grid.SaveToCsv(file name, True, False, True)`.
- To write dates and amounts in the "displayed form" (`2026/12/01`, `¥1,200`) for viewing in spreadsheet software, set the third argument to True. (When loaded again, fine values may not return.)

---

## D8. Recipes for the kinds of input

Just by setting the column's `InputKind`, the way of input changes. Write the code when creating the column.

| What you want to do | Column setting |
|---|---|
| Choose from a list (sex etc.) | `InputKind := ikComboBox; ListOnly := True; Items.CommaText := '男,女';` |
| Choose from a list, with code and name separate | `Items.Add('13=東京'); Items.Add('27=大阪');` (the grid shows the name, and the data holds the code) |
| Put a check | `DataType := dtBoolean; InputKind := ikCheck;` (click or Space toggles it without editing the row) |
| Choose only one (radio) | `DataType := dtBoolean; InputKind := ikRadio;` (only one ON in the column. With `RadioGroupBy := rgRow`, only one in the row) |
| Choose a date | `DataType := dtDate; InputKind := ikDate;` ([…] opens a date screen. It can also be typed) |
| Choose a period of dates | `DataType := dtText; InputKind := ikDateRange;` (the value is `2026-12-01~2026-12-31`) |
| Choose a color | `InputKind := ikColor;` (the value is `#RRGGBB`) |
| Choose a file or folder | `InputKind := ikFile; Filter := '画像|*.png;*.jpg|すべて|*.*';` / `InputKind := ikFolder;` |
| Choose with your own screen | `InputKind := ikButton;` + `OnCellButtonClick` (below) |
| Always require input | `Required := True;` |
| Initial value of a new row | `DefaultValue := '会社員';` |

Choosing with your own screen (`ikButton`):

```pascal
procedure TForm1.GridCellButtonClick(Sender: TObject; ADataRow, ACol: Integer;
  var AValue: string; var Accepted: Boolean);
begin
  // AValue holds the current value. Put the chosen value in it and set Accepted to True
  if FormPickAddress.Execute(AValue) then Accepted := True;
end;
```

---

## D9. Frequently asked questions

**Q. Pressing F2 does not start editing.**
Check: that `ReadOnly` is False, that `AllowEdit` is True, and that `EditTriggers` contains `etF2`. Check that a row to edit is selected (the heading, search row and row numbers cannot be edited). It also does not start when another row is already being edited (press Enter or Esc first).

**Q. Pressing Enter does not commit.**
If the input is not valid, it is not committed and goes back to that column. For example: a `Required` column is empty, a non-digit in age, a value not in the list in a list-only (`ListOnly`) column, `Ok := False` in `OnValidateRow`. To know the reason, use the `OnInvalidInput` event.

**Q. I want to write values directly from the program.**
Write `Grid.DataCell[column, data row].Value := '…'` and it is written as is (no checking, no ReadOnly, no events). When writing many, enclose it in `Grid.BeginUpdate;` and `Grid.EndUpdate;` (without them, sorting and filtering are redone at every write and it becomes slow).

**Q. I want to add a row (from the program).**
```pascal
R := Grid.AddDataRow;                  // adds an empty row at the end of the data. Returns the data row
Grid.DataCell[4, R].Value := '山田 太郎';
```

**Q. Numbers show as `######`.**
The column is too narrow. Numbers and dates are not cut off; when they do not fit, the cell is filled with `#`. Widen the column.

**Q. I want to color by condition (example: red for age 60 or more).**
```pascal
procedure TForm1.GridGetCellStyle(Sender: TObject; ACol, ARow: Integer;
  var BackColor, FontColor: TColor; var FontStyle: TFontStyles);
begin
  if (ACol = 5) and (StrToIntDef(Grid.Cell[ACol, ARow].Value, 0) >= 60) then
    BackColor := $CCCCFF;
end;
```
For a fixed color, use `Grid.Cell[3, 4].Color := clYellow;`, and for a whole column, the column's `CellColor`.

**Q. The component of the row being edited disappears when I scroll.**
When only part of the cell is visible, it is hidden. Scroll so that the whole cell is visible.

**Q. Can it be used with many rows?**
Yes. Display, sorting, searching and loading take 1 to 2 seconds for around 1 million rows. Editing is one row at a time, so it is fast regardless of the number of rows. The upper limit of rows is what memory allows (measured values are in "Notes" of TCgrid_Usage.md).

---

# Part 2: Reference

From here on are lists and tables. Look things up when you need them. The functions of TCgrid (display, search, sorting, CSV, windows and so on) are in TCgrid_Usage.md.

## 1. Overview

A grid that adds **row editing (update, add, delete, paste)** to TCgrid (TCgrid_Usage.md). Display, search, filtering, sorting, replace, CSV, selection and windows (`Cell[x, y]` etc.) are the same as TCgrid. Only what TCeditGrid adds is written here.

| Item | Content |
|---|---|
| Class name | TCeditGrid |
| Unit name | uCeditGrid.pas |
| Inherits from | TCgrid (uCgrid.pas) |
| Palette | Palette [cx/grid] (packages cxgrid; at design time cxgriddsgn) |
| Environment | Windows 11, Lazarus 5.0 or later (4.8 and earlier are not supported), FPC 3.2.2 |
| Required package | cxgrid (DateTimeCtrls is required by cxgrid) |
| Database | Connect with TCgDBLink (shows a database table and writes back committed and deleted rows. TCgDBLink_Usage.md) |

- When a row is made "being edited", the cells of that row change into input components for each column. Enter commits them all together.
- The values being edited are held in a "draft". **Until it is committed, the data, sorting and filtering do not change.** If canceled, nothing changes.
- The input components are decided per column at design time (`InputKind` of `TCgridColumn` and so on). They cannot be decided again at run time.
- Typing text directly in a cell without making the row "being edited" is not possible (only radio and check can be switched ON/OFF directly; chapter 4).
- Input checking, format, character kind, digits and IME switching use those of TCedit.

---

## 2. Flow of row editing

### 2.1 Starting to edit
| Operation | Behavior |
|---|---|
| F2, Enter, double-click (chosen with `EditTriggers`) | Starts editing the current row. Focus goes to the clicked cell (or the current cell) |
| Start typing with Japanese input (IME) | If you type Japanese with a cell merely selected, editing of that cell starts and the committed characters are put in (the original content of the cell is replaced). The text being converted and the candidate window appear at the position of that cell. Only for columns where text is typed (`InputKind` is `ikEdit`). You can continue typing as is. Enter commits |
| Insert key, `BeginAdd` | Starts editing a new row |
| Ctrl+Insert | Copies the current row and starts editing a new row |

It cannot start in these cases: `ReadOnly` is True, `AllowEdit` (for adding, `AllowAdd`) is False, a fixed cell, `Allow` was set to False in `OnBeginEdit`, or another row is already being edited.

- A row that has started editing remembers its RowId. Even if the position of the row changes by sorting or filtering, it points to the same row.
- The row being edited is seen at the same position in the grid. Until it is committed or canceled, sorting and filtering are not redone (rows do not move).

### 2.2 How it looks while editing
- The cells of the row being edited change into input components (chapter 3) for each column. `EditRowColor` (default light yellow) is painted on the whole row.
- Columns and cells that are ReadOnly (`ReadOnly` of the column, `ReadOnly` of the cell setting) do not become input components and are displayed as they are, in gray text.
- The components follow the position of the cell as you scroll, change column widths or sort. When only part of a cell is visible, the component is hidden.

### 2.3 Operations while editing
| Key / operation | Behavior |
|---|---|
| Tab, Shift+Tab | To the next or previous cell that can be entered in the row (after the last, to the first). Before moving, that cell is committed |
| Enter | **Commits the row** (`CommitEdit`) |
| Esc | **Cancels the row edit** (`CancelEdit`) |
| Clicking another row, moving with arrows | Follows `LeaveRowAction` (default lraCommit: commit and move. If it cannot commit, it does not move) |
| ←, →, Home, End | Move inside the input component (as in TCedit) |
| ↑, ↓ | Do nothing (do not move to another row) |
| F4, Alt+↓ | Opens the screen of ▼ or […] |
| Space | Toggles ON/OFF in a radio or check cell |

### 2.4 Adding a new row (BeginAdd)
`function BeginAdd(ACopyFromDataRow: Integer = -1; AInsertAt: Integer = -1): Boolean`
- Adds a new row (only a draft, not yet in the data) at the bottom of the grid, shows it, and starts editing.
- Initial values: if there is a copy source (`ACopyFromDataRow` is 0 or more), the values of that row; otherwise the column's `DefaultValue`.
- When committed, the position where it goes into the data is the end of the data if `AInsertAt` is −1, or, if 0 or more, the position of that data row (before it). After that, sorting and filtering are applied.
- If canceled, the draft is discarded and the data does not change.

### 2.5 Commit (CommitEdit)
`function CommitEdit: Boolean` (True means it was committed)
1. Commits the cell being edited with the commit of TCedit. If it cannot, goes back to that cell and returns False.
2. Checks the values of all cells: whether valid as the data type, whether `Required` columns are not empty, whether it is in the list for list-only (`ListOnly`), whether the color is `#RRGGBB`, whether the period is valid with From ≦ To. If not valid, raises `OnInvalidInput` (for an empty `Required`, `AText` is empty), goes back to the first bad cell and returns False. Setting `Accept` to True in `OnInvalidInput` accepts that value.
3. Raises `OnValidateRow` (check of the whole row). If `Ok` is False, goes back to the cell of `ErrCol` and returns False.
4. Raises `OnBeforeCommit`. If `Allow` is False, returns False (editing continues).
5. Writes. An existing row is overwritten; a new row is added (or at the position of `AInsertAt`). If a row has a radio turned ON, the other cells in the same range are turned OFF (chapter 4).
6. Ends editing (hides the components) and redoes sorting and filtering. If the row is visible, selects that row.
7. Raises `OnCellValueChange` for each column whose value changed, then `OnCommitted`.
- If nothing changed, the data is not rewritten (and sorting and filtering are not redone), and only `OnCommitted` is raised.

### 2.6 Cancel (CancelEdit)
`procedure CancelEdit`: discards the draft and ends editing. The data, sorting and filtering do not change. Raises `OnCancelEdit`.

### 2.7 Deleting rows
- Delete key (when not editing), `DeleteSelectedRows`: deletes the selected rows. If `AllowDelete` is False or `ReadOnly`, nothing is done. `OnBeforeDelete` is raised before deleting (a confirmation screen can be shown).
- It does not delete while editing.

---

## 3. Input components (InputKind)

The kinds of input and the components of a cell being edited. The resulting value is the value form of the data type of that cell.

| InputKind | Component of the cell being edited | Suitable data type | Value |
|---|---|---|---|
| ikEdit | Typed in TCedit | All | Value form of the data type |
| ikRadio | A circle. Click or Space turns it ON | dtBoolean | `1` / `0` |
| ikCheck | A check. Click or Space toggles it | dtBoolean | `1` / `0` |
| ikComboBox | TCedit + ▼. Choose from a list. It can also be typed (when `ListOnly` is False) | All | Value (code) of the chosen item |
| ikButton | TCedit (display only) + […]. Pressing raises `OnCellButtonClick` | All | The value the application returned |
| ikColor | TCedit + […] (color selection) | dtText | `#RRGGBB` |
| ikFolder | TCedit + […] (folder selection) | dtText | Folder path |
| ikFile | TCedit + […] (file selection. Uses `Filter`) | dtText | File path |
| ikDate, ikTime, ikDateTime | TCedit + […] (selection of date, time, date and time) | dtDate, dtTime, dtDateTime | `yyyy-mm-dd`, `hh:nn:ss`, `yyyy-mm-dd hh:nn:ss` |
| ikDateRange, ikTimeRange, ikDateTimeRange | TCedit (display only) + […] (selection of From and To) | dtText | `From~To` |

- When the kind of input and the data type do not match, it is handled as ikEdit (for periods, make the data type dtText).
- The TCedit of a "choose" input can also be typed into (for ikComboBox, when `ListOnly` is False). The inputs of ikButton and periods are display only.
- The selection screens (list, color, folder, file, date, period) start from the current value. Cancel leaves the value unchanged; OK puts it into the draft (it is not a commit). The period screen does not allow OK when To is earlier than From.
- `Filter` of ikFile is the same as the Filter of TOpenDialog (example: `画像|*.png;*.jpg|すべて|*.*`).
- Only one component is made per column and reused (it does not grow with the number of rows).

---

## 4. Radio and check

- The range of "only one ON" of ikRadio is decided by the column's `RadioGroupBy`.
  - rgColumn: only one ON in the same column.
  - rgRow: only one ON among the radio cells (of rgRow) in the same row.
  - Clicking an ON cell does not turn it OFF. A state where everything in the range is OFF is also possible.
- ikCheck is independent for each cell.
- **QuickToggle** (default True): when True, radio and check cells can be turned ON/OFF **directly by click or Space, without making the row "being edited".** The data is updated on the spot (sorting and filtering are redone too). While another row is being edited, it is not changed directly. For `ReadOnly`, it is not changed.
- `OnCellValueChange` is raised for each cell whose value changed by switching a radio or check.

| Method | Content |
|---|---|
| `function RadioRow(ACol: Integer): Integer` | The data row that is ON in an rgColumn column (−1 if none) |
| `function RadioCol(ADataRow: Integer): Integer` | The column that is ON in an rgRow row (grid column. −1 if none) |
| `procedure CheckAll(ACol: Integer; AOn: Boolean)` | Turns all data rows of the column ON/OFF |
| `function CheckedRows(ACol: Integer): TIntegerDynArray` | The sequence of ON data rows |

---

## 5. Paste and cut

`function PasteFromClipboard: Int64` (Ctrl+V, Shift+Insert. Only when not editing): returns the number of cells pasted.
- It reads the string on the clipboard as a table separated by tabs and line breaks (same as copying from spreadsheet software).
- The paste position is the top-left cell of the selected range. It pastes to the right and downward in the order of screen rows.
- Values are converted to the value form for each column. Cells that cannot be converted and ReadOnly columns and cells are not pasted (the number is reported in `OnPasted`). For an ikComboBox column, a value that matches a displayed name is changed to the code.
- When only one value was copied and the selected range is several cells, the same value is pasted into the whole range.
- When the rows to paste go beyond the last visible row: if `AppendOnPaste` is True, the missing rows are added (the column's `DefaultValue` is the initial value). If False, the excess is discarded.
- The whole is done as one update, and sorting and filtering are redone once at the end. It can be stopped with `OnBeforePaste`. `OnCellValueChange` for each changed cell is not raised.

`function CutToClipboard: Int64` (Ctrl+X. Only when not editing): copies the selected range to the clipboard and empties the cells that may be rewritten. Returns the number of cells emptied.
- Cells that are not emptied: ReadOnly columns and cells, radio and check columns, and `Required` columns. Cells that were already empty are not counted. The number not emptied can be known from `ASkipped` of `OnCut`.
- When the grid is `ReadOnly` or `AllowEdit` is False, it only copies and does not empty.
- `OnBeforeCut` can stop the emptying (the copy has been done).
- Ctrl+X while a row is being edited cuts the selected text inside the input box (the standard Windows behavior. Ctrl+C and Ctrl+V are the same).

### Right-click menu of a cell

Setting `CellMenu` to True shows a menu when a cell of a data row is right-clicked. It can be used in a way close to Excel's cell menu.

| Item | Behavior | Available when | Key |
|---|---|---|---|
| Cut | `CutToClipboard` | Not ReadOnly, AllowEdit is True | Ctrl+X |
| Copy | The selected range to the clipboard | Always | Ctrl+C |
| Paste | `PasteFromClipboard` | Not ReadOnly, AllowEdit is True, the clipboard has text | Ctrl+V |
| Clear contents | `ClearSelectedCells` | Not ReadOnly, AllowEdit is True | |
| Edit row | `BeginEdit` | Not ReadOnly, AllowEdit is True, a data row | F2 |
| Add | `BeginAdd` | Not ReadOnly, AllowAdd is True | Insert |
| Copy this row and add | `BeginAdd(current row)` | Same as Add, a data row | Ctrl+Insert |
| Delete row | `DeleteSelectedRows` | Not ReadOnly, AllowDelete is True, a data row | Delete |

- If the right-clicked cell is outside the selected range, only that cell is selected and then the menu is shown. When right-clicking inside the range, the selection is not changed.
- Items that cannot be used are grayed.
- While a row is being edited, the menu is not shown (inside the input box, the standard Windows menu appears).
- When `PopupMenu` is set, that takes priority and this menu is not shown.
- The right-click menu of the heading (column width, show/hide columns) is `ColumnMenu` of TCgrid.

`function ClearSelectedCells: Int64`: empties the cells of the selected range that may be rewritten (the clipboard is not used). Returns the number of cells emptied. The cells that are not emptied, and `OnBeforeCut` and `OnCut`, are the same as for cut. While editing, when ReadOnly, or when AllowEdit is False, nothing is done.

---

## 6. Properties, methods, events

### 6.1 Properties
| Property | Type | Default | Content |
|---|---|---|---|
| ReadOnly | Boolean | False | When True, editing, adding, deleting, pasting and QuickToggle are not possible |
| AllowEdit, AllowAdd, AllowDelete | Boolean | True | Allow update, add and delete |
| EditTriggers | TCgEditTriggers | [etDblClick, etEnter, etF2] | Operations that start editing |
| LeaveRowAction | TCgLeaveRowAction | lraCommit | Behavior when trying to move from the row being edited to another row (lraCommit commit and move, lraCancel cancel and move, lraStay do not move) |
| QuickToggle | Boolean | True | Turns radio and check ON/OFF directly, without row editing |
| AppendOnPaste | Boolean | False | Adds missing rows when pasting |
| CellMenu | Boolean | False | Shows a menu on right-clicking a cell of a data row |
| EditRowColor | TColor | $CCFFFF | Background color of the row being edited |
| Editing | Boolean | | Whether a row is being edited (read only) |
| EditingRowId | Int64 | | RowId of the row being edited (−1 for a new row. Read only) |
| EditingIsNew | Boolean | | Whether the row being edited is new (read only) |
| EditCol | Integer | | Column of the cell being edited (grid column. −1 if none. Read only) |
| EditValue[ACol] | string | | Draft value of column ACol (grid column) of the row being edited (value form. Readable and writable only while editing) |

The `Columns` of TCgrid have per-column `DefaultValue`, `Required`, `ListOnly`, `RadioGroupBy`, `Filter` and so on (TCgrid_Usage.md chapter 2).

### 6.2 Methods
| Method | Content |
|---|---|
| `function BeginEdit(ADataRow: Integer = -1): Boolean` | Starts editing a row (−1 is the current row) |
| `function BeginAdd(ACopyFromDataRow: Integer = -1; AInsertAt: Integer = -1): Boolean` | Starts editing a new row |
| `function CommitEdit: Boolean` | Commits the row |
| `procedure CancelEdit` | Cancels the row edit |
| `procedure DeleteSelectedRows` | Deletes the selected rows (follows `AllowDelete` and `OnBeforeDelete`) |
| `function PasteFromClipboard: Int64` | Paste |
| `function ClearSelectedCells: Int64` | Clear contents (empties the cells that may be rewritten. Does not use the clipboard) |
| `function CutToClipboard: Int64` | Cut (copies, and empties the cells that may be rewritten) |
| `RadioRow`, `RadioCol`, `CheckAll`, `CheckedRows` | Chapter 4 |

### 6.3 Events
| Event | Type | Content |
|---|---|---|
| OnBeginEdit | `(Sender; ADataRow: Integer; AIsNew: Boolean; var Allow: Boolean)` | Before editing starts. Setting Allow to False does not start it (for a new row, ADataRow is −1) |
| OnValidateRow | `(Sender; ADataRow: Integer; AIsNew: Boolean; const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer)` | Check of the whole row before the commit. AValues are the draft values (value form). ErrCol is a grid column |
| OnBeforeCommit | `(Sender; ADataRow: Integer; AIsNew: Boolean; var Allow: Boolean)` | Just before writing. Used for a confirmation screen etc. |
| OnCommitted | `(Sender; ADataRow: Integer; AIsNew: Boolean)` | After the commit (for a new row, the data row at the position where it was added) |
| OnCancelEdit | `(Sender)` | After canceling |
| OnCellValueChange | `(Sender; ADataRow, ACol: Integer)` | After a cell's value changed by commit, QuickToggle or radio switching. ACol is a grid column. Not raised by writing to a window (`Cell[]`) |
| OnInvalidInput | `(Sender; ADataRow, ACol: Integer; const AText: string; var Accept: Boolean)` | When it could not be made a value form, or `Required` is empty |
| OnCellButtonClick | `(Sender; ADataRow, ACol: Integer; var AValue: string; var Accepted: Boolean)` | The […] of ikButton. The application chooses on its own screen, puts the value in AValue and sets Accepted to True (AValue holds the current draft value) |
| OnBeforeDelete | `(Sender; ACount: Integer; var Allow: Boolean)` | Before rows are deleted |
| OnBeforePaste | `(Sender; var Allow: Boolean)` | Before pasting |
| OnPasted | `(Sender; APasted, ASkipped: Int64)` | After pasting |
| OnBeforeCut | `(Sender; var Allow: Boolean)` | In cut, before emptying (after the copy) |
| OnCut | `(Sender; ACleared, ASkipped: Int64)` | In cut, after emptying |

---

## 7. Notes

- While a row is being edited, columns cannot be rearranged (`MoveCol`, dragging a heading) (`MoveCol` returns False). Rearrange after commit or cancel. Automatic column width adjustment and show/hide columns can be used even while editing.
- The components of the row being edited are placed as child components of the grid. When writing a program that deletes or sorts rows while editing, end the editing first with `CommitEdit` or `CancelEdit`.
- Not provided: undo and redo, direct input inside a cell without row editing (except radio and check), and deciding a column's input component again at run time.
