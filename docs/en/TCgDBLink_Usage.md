# TCgDBLink User Manual

- Author: aotan083
- Date: 2026-12-08
- Version: 0.1

---

## 0. Overview

An invisible component that connects a database table (TDataSet) to TCeditGrid and TCgrid.

| Item | Content |
|---|---|
| Class name | TCgDBLink (parent: TComponent) |
| Unit name | uCgDBLink.pas |
| Package | cxgrid (runtime), cxgriddsgn (palette registration; palette cx/grid) |
| Exception | ECgDBLink |
| Types | TCgDBLinkOption, TCgDBLinkOptions, TCgDBWriteMode, TCgDBErrorAction, TCgDBErrorEvent |

Anything that is a TDataSet can be connected, such as TSQLQuery or TBufDataset. For TCsheet, use TCsDBLink (TCsheet_Usage.md).

---

## 1. Building a database input screen without code

### 1.1 What TCgDBLink does

TCgDBLink is an invisible component that **shows a database table in TCeditGrid and writes the data the user corrected back to the database**.

- **Read**: shows all rows of the DataSet in the grid. Each column is tied to a field by the column's **FieldName**.
- **Write**: when the user **commits**, **pastes** or **deletes** a row, only that row is written to the DataSet (Edit/Post, Append/Post, Delete).
- **Send to the database**: if the DataSet is a SQLdb **TSQLQuery**, it also does ApplyUpdates and the transaction's CommitRetaining after writing.
- **Write the key back**: when a new row is added, the number the database assigned (an auto-increment key) is written back to the grid row.

Input checking (data type, digits, required, choosing from a list) is done by TCeditGrid before the commit. Only values that pass the check reach the database. **This is where it is better than the standard TDBGrid.**

**Why it works on a TDataSet**: the Lazarus database components (SQLdb, ZeosLib, TBufDataset and others) are all TDataSets. By working on TDataSet, it is used the same way whatever the database (SQLite, PostgreSQL, MySQL, Firebird and so on).

**Why it does not use TDataSource**: TDataSource keeps "the current row" the same on the screen and in the DataSet. TCeditGrid holds all rows itself and does sorting and filtering itself, so there is no need to match "the current row". Reading everything and writing only the changed rows is faster, and rows do not get out of step even after sorting.

### 1.2 Placing it (no code)

Place the following components on the form and set them in the Object Inspector. This is an SQLite example.

| Component (palette) | Properties to set |
|---|---|
| TSQLite3Connection (SQLdb) | DatabaseName: the database file. Transaction: the TSQLTransaction below |
| TSQLTransaction (SQLdb) | DataBase: the connection above |
| TSQLQuery (SQLdb) | DataBase, Transaction: the two above. SQL: `select ... from table order by key` |
| TCeditGrid (cx/grid) | Align: alClient etc. Columns: the columns (1.3) |
| TCgDBLink (cx/grid) | DataSet: the TSQLQuery above. Grid: the TCeditGrid above. KeyField: the primary key field. **Active: True** |

Now, when the form opens, the database table appears. The user double-clicks a row (or presses Enter or F2), corrects it and presses Enter to commit, and it is written to the database.

To add buttons, just call a built-in operation in one line.

| Button | Calls |
|---|---|
| Add | `Grid.BeginAdd` |
| Delete | `Grid.DeleteSelectedRows` |
| Reload | `Link.Load` |

### 1.3 Tying columns to fields

Put the name of the field in the column's (Columns) **FieldName**. Upper and lower case are not distinguished.

- A **column that is not tied** (FieldName empty) is a column unrelated to the database. It is not read and not written. It can be used for a memo column, for example.
- **The order of the columns and the order of the fields may differ.** You can also show only some of the fields. Even if the user rearranges the columns, the same field is written.
- **If no column has a FieldName**, TCgDBLink creates the columns from the fields (handy for a quick look). The columns it creates are as follows.

| Field type | Column data type | Other settings |
|---|---|---|
| String | Text (dtText) | Digits (MaxLength) = field size |
| Integer, auto-increment | Integer (dtInteger) | An auto-increment field is read only (ReadOnly) |
| Decimal | Decimal (dtFloat) | |
| Currency, BCD | Amount (dtCurrency) | |
| Date, time, date and time | Date, time, date and time | |
| Boolean | True/false (dtBoolean) | Input is a check box (ikCheck) |

For every column, if the field is read only the column is ReadOnly, and if the field is required (Required) the column is required too. The heading is the field's DisplayLabel. BLOB fields (images etc.) and fields whose Visible is False do not become columns.

When you create the columns yourself, choose the data types to match the fields. **Make the column of an auto-increment key ReadOnly** (because the database assigns it).

### 1.4 When to write (WriteMode)

| WriteMode | Written when | Suited to |
|---|---|---|
| gwImmediate (default) | Each time a row is committed, pasted or deleted, the part for that operation is written | An ordinary input screen. The user does not have to press "Save" |
| gwOnApply | All at once when the application calls `Link.Apply` | A screen where everything should be sent together with a "Save" button |

Even in the immediate form, the write happens not at the moment a row is committed but **when the operation has finished and control returns to message processing**. This is so that even if a paste changes 100 rows, they are written together in one go.

### 1.5 Sending to the database (goAutoApply in Options)

SQLdb's TSQLQuery does not send to the database just by Post (ApplyUpdates and Commit are needed). **goAutoApply** (on by default) makes TCgDBLink do this after writing.

- If the DataSet is a **TSQLQuery**, it does ApplyUpdates, and if the transaction is a TSQLTransaction, CommitRetaining (the transaction is not closed, so the query stays open).
- With **other DataSets** (ZeosLib etc.) it does nothing. Send with that DataSet's own method in **OnAfterApply**.
- If you remove goAutoApply, sending is the application's job (for example when you want to put it in one transaction with other processing).

### 1.6 When writing fails

When the database does not accept a value (type mismatch, violation of a unique constraint and so on), TCgDBLink calls **OnApplyError**.

- If you set **AAction to geSkip**, that row is skipped and the rest are written.
- If you **do nothing** (leave it geAbort), the rest are written and then the exception **ECgDBLink** is raised. The message contains the value that could not be written and the reason.
- In the **immediate form**, the row that could not be written is **returned to the database value** (a new row is removed from the grid). This is so that the grid and the database do not stay out of step.
- In the **batch form**, a row that could not be written stays "changed". Correct it and Apply again.

### 1.7 Things to watch

| Matter | What happens / what to do |
|---|---|
| The application did Grid.Clear or LoadFromCsv | The correspondence between rows and the database is lost, so TCgDBLink **does not write until reloaded** (Detached is True). It never deletes the database rows wholesale. Load connects it again |
| Someone else changed the database | It does not show in the grid. It shows after Load (reload) |
| A key column was corrected | The row is found by the key as it was read and rewritten (a screen for correcting primary keys is not usually made, though; make key columns ReadOnly) |
| Sorted or filtered | Rows can still be corrected as they are. Rows are told apart by their own row number, not by the visible order |
| KeyField left empty | The first field is used as the key |
| Large tables | Load reads all rows. 62 ms for 20,000 rows by 7 columns (reference value). For a table with hundreds of thousands of rows, narrow it with the SQL where clause |
| goAutoFitCols | After reading, the column widths are fitted to the contents. Remove it from Options if you want to set the widths yourself |

### 1.8 Sample: demo\Lazarus\tcEditGridDB

A sample that corrects a table of goods (ID, code, name, unit price, stock, arrival date, in stock) with SQLite. Open `tcEditGridDB.lpi` and run it.

- On the first start, it creates `goods.db` next to the application and puts in 4 sample rows.
- The components are created in code, but all that is done is "set the properties" as in the table of 1.2. Not one line is written for the processing that writes to the database.
- The "Add", "Delete" and "Reload" buttons only call the one line in 1.2.
- If there is no `sqlite3.dll`, it uses `winsqlite3.dll` that comes with Windows (in the 64-bit case).

---

## 2. Reference (TCgDBLink)

The component is in `uCgDBLink` (package cxgrid). Besides TCeditGrid, TCgrid can also be connected as Grid (with TCgrid, rows corrected from code are written).

### 2.1 Properties (shown in the Object Inspector)

| Property | Type | Default | Content |
|---|---|---|---|
| Active | Boolean | False | Reads when set to True. If set to True at design time, it reads when the form opens |
| DataSet | TDataSet | | The DataSet to read and write (TSQLQuery, TBufDataset etc.) |
| Grid | TCgrid | | The grid to connect (TCeditGrid, TCgrid) |
| KeyField | string | empty | The field that tells rows apart (primary key). If empty, the first field |
| Options | TCgDBLinkOptions | [goAutoApply, goAutoFitCols] | goAutoApply: for a TSQLQuery, after writing it also does ApplyUpdates and CommitRetaining. goAutoFitCols: after reading, fits the column widths to the contents |
| WriteMode | TCgDBWriteMode | gwImmediate | gwImmediate: writes at every operation. gwOnApply: writes all at once with Apply |

### 2.2 Properties (read from code)

| Property | Type | Content |
|---|---|---|
| DeletedCount | Integer | Number of rows deleted in the latest Apply |
| Detached | Boolean | The grid was emptied (Clear, CSV load), so nothing is written until reloaded |
| InsertedCount | Integer | Number of rows added in the latest Apply |
| SkippedCount | Integer | Number of rows skipped because they could not be written in the latest Apply |
| UpdatedCount | Integer | Number of rows corrected in the latest Apply |

### 2.3 Methods

| Method | Content |
|---|---|
| Apply: Integer | Writes the changed, added and deleted rows to the DataSet and returns the number of rows written. It can also be called in the immediate form (it writes what is waiting right away) |
| KeyOfRow(ADataRow): string | The key of a data row. Empty for a row not yet in the database |
| Load | Shows all rows of the DataSet in the grid (the previous rows are removed). Opens the DataSet if it is closed |
| Modified: Boolean | Whether there are changes not yet written |
| RowOfKey(AKey): Integer | The row (data row number) of the key value. -1 if there is none |

### 2.4 Events

| Event | When called | Use |
|---|---|---|
| OnAfterApply | After writing to the DataSet (after the sending of goAutoApply) | Sending to the database with a DataSet other than TSQLQuery. Showing the state |
| OnAfterLoad | After reading | Showing the count. Adjusting the columns after reading |
| OnApplyError | When a row could not be written | Setting AAction to geSkip skips the row and continues. ADataRow is the data row (-1 when deleting) |

### 2.5 Code examples

**Writing all at once with a "Save" button** (when WriteMode is gwOnApply):

```pascal
procedure TForm1.SaveButtonClick(Sender: TObject);
var
  N: Integer;
begin
  N := Link.Apply;   // number of rows written
  StatusLabel.Caption := Format('%d 行を保存しました', [N]);
end;
```

**Asking about unsaved changes before closing**:

```pascal
procedure TForm1.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if Link.Modified then
    case MessageDlg('保存していない変更があります。保存しますか', mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
      mrYes: Link.Apply;
      mrCancel: CanClose := False;
    end;
end;
```

**Skipping rows that could not be written and reporting them later**:

```pascal
procedure TForm1.LinkApplyError(Sender: TObject; ADataRow: Integer; E: Exception;
  var AAction: TCgDBErrorAction);
begin
  FErrors.Add(Format('%d 行目：%s', [ADataRow + 1, E.Message]));
  AAction := geSkip;
end;
```
