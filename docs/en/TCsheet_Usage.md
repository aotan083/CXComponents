# TCsheet User Manual

- Author: aotan083
- Version: 4.20 (2026-12-08. The descriptions of shapes and charts were moved to a separate file, `TCsheet_ShapeChart_Draft.md` (a draft); this manual does not cover shapes and charts. Added the functions to paste an image from the clipboard and to put one out. The history is in Appendix B)

---

## Contents

- **Introduction**
  - [A. What is TCsheet](#a-what-is-tcsheet)
  - [B. The components and their roles](#b-the-components-and-their-roles)
  - [C. Getting ready to use it](#c-getting-ready-to-use-it)
  - [D. How to read this manual (the writing conventions)](#d-how-to-read-this-manual-the-writing-conventions)
- **Part 1 Limits**
  - [1. Limits](#1-limits) (the number and size of sheets, file formats, what it cannot do)
- **Part 2 How to use it**
  - 2-1 Using it on screen: [2. Using it on screen (the same operations as Excel)](#2-using-it-on-screen-the-same-operations-as-excel)
  - 2-2 Using it from a program:
    - [3. Building the screen (placing the components on a form)](#3-building-the-screen-placing-the-components-on-a-form)
    - [4. Writing and reading cell values](#4-writing-and-reading-cell-values)
    - [5. Applying formats](#5-applying-formats)
    - [6. Working on ranges (insert, sort, copy, and so on)](#6-working-on-ranges-insert-sort-copy-and-so-on)
    - [7. Reading and saving files](#7-reading-and-saving-files)
    - [8. Using formulas](#8-using-formulas)
    - [9. Changing the components to suit your application (buttons, menus, events)](#9-changing-the-components-to-suit-your-application-buttons-menus-events)
  - 2-3 Using it without a screen: [10. Using it in a program without a screen (the data layer)](#10-using-it-in-a-program-without-a-screen-the-data-layer)
  - 2-4 Databases: [11. Making it a database front end](#11-making-it-a-database-front-end)
- **Part 3 Features (comparison with others)**
  - [12. Features](#12-features) (for the comparison, see the specification `TCsheet_Spec.md`)
- **Part 4 Reference (for looking things up)**
  - R1. Types / R2. TCsheet / R3. TCsheetBook / R4. The screen components / R5. Commands / R6. Number formats / R7. Key operations / R8. File formats / R9. The data layer / R10. TCsDBLink (database)
- **Appendices**
  - A. Correspondence with Excel VBA / B. Revision history

---

# Introduction

## A. What is TCsheet

**Why it was made**

When trying to build an application that uses a table (grid) in Lazarus, there was no component that was really usable.

- Driving Excel with `CreateOleObject` is unstable, and it does not work on a PC where Excel is not installed.
- With `TStringGrid` and `TDrawGrid` you cannot sort, search, replace, format, or use functions.
- You also had to write the code for reading and writing files yourself.

So **TCedit, TCeditGrid, TCgrid and TCsheet** were made: an input field (TCedit), a table with input (TCeditGrid), a table that handles a large amount of data fast (TCgrid), and a spreadsheet that works like an Excel sheet (TCsheet).

**Relationship with Microsoft Excel**

Excel is used as a reference when checking behavior. However, the code, icons and functions were all written and verified independently, and are **completely separate** from Microsoft Excel. No Excel code, images or documents are used. Where this manual says "the same as Excel", it means that the results and the way of thinking about operations were matched.

TCsheet is a **spreadsheet component** to build into a Lazarus (Free Pascal) application. Place it on a form and you get almost the same screen and operations as an Excel sheet.

**What the user (the person using the screen) can do**

- Click a cell and type a value or a formula (typed the same way as in Excel).
- Apply formats (number format, font, color, borders, alignment).
- Insert and delete rows and columns, sort, copy and paste, fill, find and replace.
- Undo (Ctrl+Z) and redo (Ctrl+Y).
- Use several sheets (switched with the tabs at the bottom).

**What the program (the person building the application) can do**

- From code, read and write cells, apply formats, sort, and read and write files. You write in Pascal what you would do in Excel VBA.
- Files: xlsx (Excel), ods (LibreOffice), xls (Excel 97–2003), CSV, HTML, Markdown and its own format can be read and written.
- Formulas are calculated. There are a little over 360 functions, made so that the results are the same as Excel's.

**Differences from Excel**

- It does not use Excel. It works on a PC where Excel is not installed. No VBA and no DLL are needed.
- It is a component of an application, so adding buttons and menus and stopping input are decided by the application (Chapter 9).
- Even a program without a screen (console, server, batch) can build a table, calculate and make files (Chapter 10).

**Examples of suitable uses**

- Input tables, list tables and summary tables inside a business application.
- Read an xlsx, take out the values and pass them to another process.
- Turn the result of a summary into an xlsx with formats and hand it over.

## B. The components and their roles

TCsheet is made of several components with different roles.

```
┌─ TCsheetBook (the book: the container for everything) ───────┐
│ ┌ TCsheetToolbar (button row: bold, color, insert, ...) ───┐ │
│ └────────────────────────────────────┘ │
│ ┌ TCsFormulaBar (formula bar: the address and the cell content) ┐ │
│ └────────────────────────────────────┘ │
│ ┌ TCsheet (the sheet: a table of cells. One at a time) ───┐ │
│ │   A    B    C                               │ │
│ │ 1                                           │ │
│ └────────────────────────────────────┘ │
│ ┌ TCsSheetTabs (sheet tabs: Sheet1, Sheet2, ...) ─────────┐ │
│ └────────────────────────────────────┘ │
│ ┌ TCsStatusBar (status bar: sum, average, zoom) ──────────┐ │
│ └────────────────────────────────────┘ │
└──────────────────────────────────────┘
```

| Component | Role | In Excel terms |
|---|---|---|
| **TCsheetBook** | A container that gathers the sheets. It adds, deletes and switches sheets, and reads and writes files for the whole book. By default it holds the 4 components below inside (all-in-one) | The workbook (Workbook), and the frame of Excel's screen |
| **TCsheet** | One sheet. The body of the table of cells. It holds cell values, formats, formulas and undo | The worksheet (Worksheet) |
| **TCsheetToolbar** | A strip with buttons for formats and so on | The "Home" tab of the ribbon |
| **TCsFormulaBar** | A strip that shows the address (name box) on the left and the cell content (the text of the formula) on the right | The formula bar |
| **TCsSheetTabs** | The sheet tabs. Click to switch; [+] adds a sheet | Sheet tabs |
| **TCsStatusBar** | The sum, average and count of the selected range, and a zoom slider | The status bar |

Usually **placing just one TCsheetBook** gives an Excel-style screen (3.1). If you want to place only the formula bar somewhere else, or do not need the button row, you can place the components separately (3.2).

For when you do not use a screen, there are also components without a screen (Chapter 10).

| Component (no screen) | Role |
|---|---|
| **TCsWorkbook** | The book (no screen). It holds the sheets and the calculation of formulas |
| **TCsSheetData** | One sheet (no screen). TCsheet uses this inside |

## C. Getting ready to use it

1. Install the design-time package **cxgriddsgn** in Lazarus (in "Package" → "Open package file", open `packages\cxgriddsgn.lpk` → Install). The runtime packages **cxgrid** (the screen; TCedit, TCgrid and TCeditGrid are in it too) and **cxsheetcore** (formulas and the data layer) are installed together as required packages.
2. The component palette of the IDE gets pages **cx/grid** and **cx/ext**. **TCsheet is on cx/grid** (the page that gathers the components for screens that use tables; you choose it side by side with TCgrid and TCeditGrid), and **TCsheetBook, TCsDBLink and others are on cx/ext**. How to choose: if you need formulas, formats and files (xlsx and so on), TCsheet; if you want to view, search and sort a large amount of data (from 1 million rows) fast, TCgrid; if you also need input, validation and writing back to a database in that table, TCeditGrid.
3. The unit to use in code is **`uCsheet`** (`uses uCsheet;`). When you place a component on a form, the IDE adds it automatically, and cxgrid is added to the project's required packages.

| Package | Content | When it is needed |
|---|---|---|
| `cxgrid` | The screen components (TCsheetBook, TCsheet and its parts, TCsDBLink; TCedit, TCgrid and TCeditGrid are in it too) | When used on a screen |
| `cxsheetcore` | Formulas and the data layer (`uCsData`, `uCsDataFile`). Does not use the LCL | A program without a screen (Chapter 10) needs only this |
| `cxgriddsgn` | Registration in the palettes cx/grid and cx/ext (TCsheet, TCgrid, TCeditGrid, TCsheetBook and so on; used only in the IDE) | When placing components in the IDE |
| `cxsheetprint` | The windows for print preview and print settings (9.8) | When using print preview and PDF on a screen |
| `cxsheetprintcore` | Page layout for printing and PDF. Does not use the LCL (9.8) | When making a PDF in a program without a screen |

The packages for shapes and charts (`cxsheetshape`, `cxsheetshapecore`, `cxsheetchart`, `cxsheetchartcore`) have not yet been worked up to a usable state, so this manual does not cover them (draft: `TCsheet_ShapeChart_Draft.md`).

Working examples are in `demo\Lazarus`.

| Example | Content |
|---|---|
| `cxSheet` | An Excel-style spreadsheet application. In addition to the main menu, button row, formula bar, sheet tabs and status bar, print preview and PDF (file) are built in. It can open and save xlsx, ods, CSV and so on. The font used for PDF is in the `fonts` folder next to the application |
| `tcSheet` | A small example with the components just placed (a TCsheetBook and 2 sheets) |
| `tcSheetDB` | An example that shows a database table in TCsheet and edits it (TCsDBLink) |
| `tcSheetHeadless` | An example that reads a file, calculates and writes, without a screen (Chapter 10) |
| `tcEditGrid`, `tcEditGridDB` | An example of TCeditGrid, and an example connected to a database (TCgDBLink) |

## D. How to read this manual (the writing conventions)

This section explains the way of writing in the manual and the basic rules of TCsheet. Reading it first makes the code later on easier to read.

### D-1. Cell numbers are in the order "column, row", counted from 0

In TCsheet code, when you point to a cell by **number**, the **column comes first and the row second**, and both are counted **from 0**.

| Cell | Written by number | Written in A1 form |
|---|---|---|
| A1 | `Cell[0, 0]` | `CellA1['A1']` |
| B3 | `Cell[1, 2]` (B is the 2nd column so 1, and the 3rd row so 2) | `CellA1['B3']` |
| AA10 | `Cell[26, 9]` | `CellA1['AA10']` |

> **Note the difference from Excel VBA**: VBA's `Cells(3, 2)` is in the order "row, column" counted from 1 (B3). TCsheet's `Cell[1, 2]` is in the order "column, row" counted from 0 (B3). It is easy to mix up, so if in doubt, use the `CellA1['B3']` form.

### D-2. A range is a `TCsRange` (the numbers of the top left and the bottom right)

A range (A1:D3 and so on) is expressed by the type `TCsRange`. Inside it are 4 numbers: the column and row of the top left (`Col1`, `Row1`) and the column and row of the bottom right (`Col2`, `Row2`). There are two ways to make one.

```pascal
R := Sheet.RangeOf('A1:D3');      // from text ('A:A' is the whole of column A, '3:5' is rows 3 to 5)
R := CsRange(0, 0, 3, 2);         // from numbers (from column 0, row 0 to column 3, row 2 = A1:D3)
```

### D-3. How to read the code examples

- The examples are written as if inside a method of the form. `Book` is the TCsheetBook placed on the form, and `Sheet` is its sheet (`Sheet := Book.ActiveSheet;`).
- What follows `//` explains that line.
- Variable declarations (`var`) are left out in some places to keep the examples short. You can look up the types in R1 of Part 4.

### D-4. Kinds of values

A cell value has the following kinds (type `TCsKind`). When you write text into a cell, TCsheet decides the kind by the same rules as when it is typed.

| Kind | Name | Example of the written text | The value it holds |
|---|---|---|---|
| Empty | `ckEmpty` | `''` | None |
| Text | `ckText` | `'apple'`, `'''090'` (the leading `'` is the mark for "keep as text") | Text (`090`) |
| Number | `ckNumber` | `'12'`, `'1,200'`, `'12%'`, `'2026/12/1'`, `'9:30'` | A number (dates and times are numbers too. D-5) |
| Boolean | `ckBool` | `'TRUE'`, `'FALSE'` | True or false |
| Formula | `ckFormula` | `'=B2*2'` | The formula, and the calculated result |
| Error | `ckError` | `'#N/A'` | An error value |

### D-5. Dates and times are held as "numbers"

Dates and times are held as **serial values**, the same as in Excel (the number of days counting 1 January 1900 as 1; a time is a fraction with 1 day as 1). 2026/12/1 is 46357, and 12:00 is 0.5. How it looks (`2026/12/1` or `December 1, 2026`) is decided by the format (number format) (Chapter 5).

### D-6. Colors are TColor

Colors are specified with Lazarus's `TColor` (a name such as `clRed` or `clWhite`, or a number `$00BBGGRR`). When written as a number, the order is **blue, green, red**. `$00467321` is a green with red $21, green $73 and blue $46.

### D-7. Exceptions

Mistakes in code are reported by exceptions.

| Exception | When it occurs |
|---|---|
| `ECsRef` | When you point to a cell outside the sheet, an invalid address (such as `'B0'`), or an invalid range |
| `ECsSort` | When you sort a range that cannot be sorted (for example, one that contains merged cells) |
| `ECsFormat` | When the format of the file being read is invalid (the content of the sheet then stays as it was before reading) |

---

# Part 1 Limits (what it can and cannot do)

This is what you need to know first when deciding whether to use TCsheet.

## 1. Limits

### 1.1 The number and size of sheets

| Item | Lower limit | Upper limit / default | Description |
|---|---|---|---|
| Number of sheets in a book | 1 sheet | No limit (as far as memory allows) | The last sheet cannot be deleted (`DeleteSheet` returns False) |
| Number of visible sheets | 1 sheet | | You cannot hide all the sheets |
| Number of rows in a sheet | 1 row | On screen: 1,048,576 rows (default 1,000 rows). Without a screen: default 1,048,576 rows, no limit by setting | On screen it is the same limit as Excel, changed with `SheetRowCount` (→ 4.5). The setting without a screen is in 10.5. The limit for each file format is in 1.2 |
| Number of columns in a sheet | 1 column | 16,384 columns = A to XFD (default 26 columns = A to Z) | The same limit as Excel. Changed with `SheetColCount` |
| Number of cells in use | | As a guide, even 1 million does not stop opening, scrolling or selecting | Empty cells use no memory (→ Specification 3) |
| Sheet name | 1 character | 31 characters | `\ / ? * [ ] :` cannot be used. Do not put `'` at the start or the end (the same as Excel) |
| Number of undo steps | 0 (not recorded) | Default 100 | Changed with `UndoLimit`. When one operation is very large, old records are dropped at a total of 1 million items |
| Zoom | 10 % | 400 % | |
| Call depth of your own functions (LAMBDA) | | 256 levels | Beyond that, `#NUM!` |

### 1.2 File formats that can be read and written

○ means it can, × means it cannot.

| Format | Extension | Read | Write | Sheets | Row limit (per sheet) | Main limits |
|---|---|---|---|---|---|---|
| Excel | .xlsx | ○ | ○ | All | 1,048,576 | Shapes and charts are not read or written (1.3) |
| Excel 97–2003 | .xls | ○ | ○ | All | 65,536 | Up to 256 columns. Images cannot be written. Colors are matched to 56 colors. Formats older than Excel 95 cannot be read |
| LibreOffice (OpenDocument) | .ods | ○ | ○ | All | 1,048,576 | Some number formats become General |
| TCsheet's own format | .cxls | ○ | ○ | All | None | Everything TCsheet holds can be restored as it is (the content is binary; the same file on Windows and Linux) |
| CSV | .csv | ○ | ○ | The current sheet only | None | Values only (no formats). The character code is UTF-8, UTF-8 (with BOM) or Shift_JIS. It is detected automatically when reading |
| HTML table | .html, .htm | ○ | ○ | Write: the current sheet only. Read: one sheet per table | None | Conditional formatting and protection are not written |
| Markdown table | .md | ○ | ○ | Same as above | None | When writing, formulas become their result values. Formats are only bold, italic, strikethrough and column alignment |
| Wiki table (MediaWiki) | .wiki | ○ | ○ | Same as above | None | When writing, formulas become their result values |
| Excel 2003 XML, PDF, files with a password | | × | × | | | Cannot be read or written |

**Which to store in**
- If the number of rows is within the limit, **.xlsx** is recommended (it can hold formats and formulas, and can be exchanged with other Office products).
- If it exceeds the limit, **.cxls** is recommended (it can store formats and formulas as they are).

The details of each format (what it can and cannot hold) are in Chapter 4 of the specification `TCsheet_Spec.md`. What could not be held when reading is told by the "report" of the reading (→ 7.3).

### 1.3 What it cannot do

These are things Excel has and TCsheet does not. When read from an xlsx or the like, they are dropped and told by the "report".

| Category | What it cannot do |
|---|---|
| Drawings and charts | Shapes and charts (including SmartArt and WordArt). Not yet covered by the manual (a draft: `TCsheet_ShapeChart_Draft.md`). When read from an xlsx, they are dropped and told by the "report" |
| Data features | PivotTables; tables (the format of Excel's "Format as Table" can be applied, but it does not work as a table); filters (AutoFilter); data validation (drop-down lists); importing external data |
| Printing | Direct printing on paper (print preview and PDF output are possible, in a separate package. 9.8. Make a PDF and you can print it from any PC) |
| Macros | VBA macros (not run, and not read from files either). Operate with Pascal code instead (2-2 of Part 2) |
| Formulas | References to other files (workbooks) (`[Book2.xlsx]Sheet1!A1`); references that combine several ranges (`(A1,C1)`); functions that Excel has and TCsheet does not (161 of Excel's 524; written in a formula they give `#NAME?`. → Specification 2.1) |
| Screen | Moving the selected range by drawing a frame (do it with cut and paste); text written from right to left (Arabic and so on); drawing diagonal borders (they are held in the file) |
| Files | Co-authoring; threaded comments (read as old-style notes); theme colors (only partly) |

---

# Part 2 How to use it

How to use TCsheet divides into 4 by purpose.

| | Way of using it | When | Chapter |
|---|---|---|---|
| 2-1 | **Use it on screen** (the same operations as Excel) | The user of the application makes and edits tables with the mouse and keys | Chapter 2 |
| 2-2 | **Use it from a program** (operate sheets and cells with Pascal code. Instead of Excel macros) | The application makes tables, puts in values, applies formats and makes files | Chapters 3–9 |
| 2-3 | **Use it without a screen** (headless) | In a program with no form (batch, server), read a table made on screen (xlsx and so on) and calculate, or make one and save it | Chapter 10 |
| 2-4 | **Make it a database front end** | Show the values of a database in a table and write the values the user changed back to the database | Chapter 11 |

## 2. Using it on screen (the same operations as Excel)

This chapter is for the **people who use** an application that has TCsheet built in. The operations are almost the same as Excel. However, the application may have stopped some operations (read-only, hidden buttons, and so on. → Chapter 9 and 6.8).

### 2.1 The parts of the screen

```
┌───────────────────────────────────────────────┐
│ Button row (undo, paste, font, alignment, number, cells, freeze, edit) │
├──────┬────────────────────────────────────────┤
│ Name box │ ✕ ✓ fx │ Formula bar (cell content)                │
├──────┴────────────────────────────────────────┤
│     A     B     C     D   …   ← column headers                       │
│ 1  cell                                                              │
│ 2         ■ ← the square at the bottom right of the selection (fill handle) │
│ …  ← row numbers                                                     │
├───────────────────────────────────────────────┤
│ [Sheet1][Sheet2][+]  ← sheet tabs                                    │
├───────────────────────────────────────────────┤
│ Ready        Average: 2  Count: 3  Sum: 6     ─●─ 100%   │ ← status bar
└───────────────────────────────────────────────┘
```

| Part | What it does |
|---|---|
| Button row | Buttons that work like Excel's "Home" tab. When the width is not enough, they wrap group by group |
| Name box | The address of the current cell. Type an address (`B5`) or a name and press Enter to go there. Select a range and then type a new name to give the range that name |
| Formula bar | The content of the current cell (the text of the formula, for a formula). You may edit here too. `fx` is the window to choose and insert a function |
| Sheet tabs | Click to switch sheets. [+] adds one. Double-click to rename. Drag to change the order. Right-click for insert, delete, move left / right, hide and unhide |
| Status bar | The state "Ready" or "Enter". When you select two or more number cells, it shows the average, count and sum. The slider on the right zooms in and out |

### 2.2 Typing and editing

- **Typing**: click a cell, type, and press Enter to confirm. The previous content is replaced. Esc cancels.
- **Editing**: double-click the cell or press F2 to edit from the end of the current content.
- **A line break inside a cell**: Alt+Enter.
- **Numbers and dates**: if you type `1234`, `2026/12/1`, `9:30`, `¥1,000` or `10%`, it becomes a number, and a number format that fits the form is applied automatically.
- **Text that looks like a number**: put `'` at the start (`'090`) to keep it as text.
- **Formulas**: type from `=` (`=B2*C2`). How to write formulas is in Chapter 8.
- **Clearing**: Delete clears the content of the selected range (formats remain).

### 2.3 Selecting

| What you want to do | Operation |
|---|---|
| Select a range | Drag with the button held. Or Shift+arrow, Shift+click |
| A whole column or row | Click the column header or the row number (Ctrl+Space, Shift+Space) |
| Everything | Ctrl+A. Or click the corner at the top left |
| To the edge of the data | Ctrl+arrow |
| To a distant place | Type the address in the name box and press Enter |

### 2.4 Applying formats

- **Button row**: bold, font, color, borders, alignment, number format (currency, percent, thousands separator, decimal places) and so on.
- **The Format Cells window**: Ctrl+1. It sets the number format, alignment, font, borders, fill and protection together.
- **Right-click**: a small row of format buttons (the mini toolbar) and a menu appear.
- **Copying a format**: press "Format Painter" in the button row and then select the range to copy it to.
- **Conditional formatting**: changes the color according to the value (add rules from the button row).

### 2.5 Copy, paste and series

- **Copy and paste**: Ctrl+C, Ctrl+X, Ctrl+V. Between TCsheets the formats are copied too. With other applications (Excel and so on), it is copied as text. To paste only values or only formats, use the ▼ of Paste in the button row, or the right-click menu.
- **Images on the clipboard**: a screenshot, or an image copied in another application, can be pasted into the sheet as an image with Ctrl+V (also Paste in the button row and in the right-click menu). It is held as PNG when pasted, so saving, undo, printing and PDF work the same as for an image put in from a file. The size is the image's pixel count taken as points (the same as when put in from a file), and can be changed with the handles after pasting. The position follows the same rule as for objects such as shapes: if an image or object is selected, it is placed slightly shifted from that position; if not, it is placed at the position of the selected cell. Ctrl+C and Ctrl+X while an image is selected put that image on the clipboard (it can be pasted into other applications too). When the clipboard also holds text (such as cells copied from Excel), the text is pasted in preference to the image. It cannot be pasted when the sheet is read-only or protected.
- **Fill handle**: drag the square at the bottom right of the selection to continue the entries (`1, 2` → `3, 4, 5…`, `Jan` → `Feb…`, `Mon` → `Tue…`, dates). Holding Ctrl while dragging swaps copy and series. Double-clicking the square fills down to the end of the neighboring column.
- **Fill down and right**: Ctrl+D, Ctrl+R.
- **Creating a series**: ▼ of Fill in the button row → "Series" (set the step, stop value and date unit).

### 2.6 Working on rows, columns and cells

- **Insert and delete**: right-click a header → "Insert", "Delete". For cells, Ctrl++ and Ctrl+- (a window appears to choose the direction to shift).
- **Width and height**: drag the border of a header. Double-click the border to fit the content.
- **Hide and show again**: right-click a header → "Hide", "Unhide".
- **Merge**: "Merge & Center" in the button row and its ▼.
- **Freeze**: "Freeze Panes" in the button row (top row, first column, up to the selection).

### 2.7 Sort, find and totals

- **Sort**: select a range and use Sort in the button row (ascending, descending). To sort by several columns, use "Custom Sort".
- **Find and replace**: Ctrl+F, Ctrl+H.
- **Totals and so on**: AutoSum in the button row (sum, average, count, max, min). `fx` in the formula bar (Shift+F3) opens a window to choose and insert a function.

### 2.8 Sheets, undo and zoom

- **Sheets**: [+] on the tabs adds one. Double-click renames. Right-click for delete, move and hide.
- **Undo and redo**: Ctrl+Z, Ctrl+Y (also in the button row).
- **Zoom in and out**: Ctrl+wheel, or the slider of the status bar.

The list of keys is in R7.

## 3. Building the screen (placing the components on a form)

This chapter explains how to build a spreadsheet screen on the form of an application.

### 3.1 The easiest way: place one TCsheetBook

1. From **cx/ext** in the component palette, choose **TCsheetBook** and place it on the form.
2. In the object inspector, set `Align` to `alClient` (fills the form).
3. Run it. From the top you get "button row, formula bar, sheet, sheet tabs, status bar", and you can use it the same as Excel. There is one sheet (`Sheet1`).

To make it in code, write this (in the form's `OnCreate` and so on).

```pascal
Book := TCsheetBook.Create(Self);   // Self (the form) is the owner. It is freed together when the form is closed
Book.Parent := Self;                // show it on the form
Book.Align := alClient;             // spread it over the whole form
```

To hide some of the strips, set `ShowToolbar` (button row), `ShowFormulaBar` (formula bar), `ShowTabs` (sheet tabs) or `ShowStatusBar` (status bar) to `False` (all `True` by default).

```pascal
Book.ShowToolbar := False;          // do not show the button row
```

### 3.2 Separate the components and place them wherever you like

In the all-in-one TCsheetBook, the order of the strips (from the top: button row, formula bar, sheet, ...) is fixed. In cases like the following, place the components separately.

- You want to put the formula bar away from the sheet (inside another panel and so on).
- You want to replace the button row with your own toolbar, so TCsheet's button row is not needed.
- You want to put only the status bar at the very bottom of the form.

The steps are as follows.

1. Place a TCsheetBook and set **`UseBuiltIn` to `False`**. The 4 strips inside are gone and only the sheet remains.
2. Place the components you use (TCsheetToolbar, TCsFormulaBar, TCsSheetTabs, TCsStatusBar) anywhere on the form. Do not place the ones you do not use.
3. For each placed component, choose the TCsheetBook of step 1 in its **`Book`** property. The component and the book are now connected, and when you switch sheets, the component also points to the new sheet.

```pascal
Book := TCsheetBook.Create(Self);
Book.Parent := Self;
Book.UseBuiltIn := False;            // do not hold the strips inside
Book.Align := alClient;

Formula := TCsFormulaBar.Create(Self);
Formula.Parent := Panel1;            // place it inside another panel
Formula.Align := alTop;
Formula.Book := Book;                // connect to the book

Status := TCsStatusBar.Create(Self);
Status.Parent := Self;
Status.Align := alBottom;
Status.Book := Book;
```

> **Note on the order**: by a Lazarus rule, components placed in the same direction (`alTop` with `alTop`, `alBottom` with `alBottom`) are lined up in order of smaller `Top`. When you make them in code, decide `Top` so that the order from the top is as you want (for example, button row `Top := 0`, formula bar `Top := 500`).

### 3.3 Place only TCsheet

When one sheet is enough (no tabs are needed), you can **place a TCsheet directly on the form** without using TCsheetBook.

- When you use components such as the formula bar, choose that TCsheet in the **`Sheet`** property instead of `Book`.
- If you choose the TCsheet in `Sheet` of the sheet tabs (TCsSheetTabs), you can add sheets at runtime ([+] stacks a sheet in the same place with the same look, and you switch with the tabs). You get the added sheets with `Csheet1.SheetGroup.Sheets[i]`. The first sheet placed on the form cannot be deleted.

## 4. Writing and reading cell values

### 4.1 Getting the current sheet

When you use TCsheetBook, first get the sheet to work on.

```pascal
Sheet := Book.ActiveSheet;          // the sheet now shown on screen (Excel's ActiveSheet)
Sheet := Book.Sheets[0];            // the 1st sheet (numbers start from 0)
Sheet := Book.ByName('Sales');      // look it up by name (nil if none)
```

### 4.2 Writing to a cell

To write to a cell, put **text** into `Cell[column, row]` (numbers) or `CellA1['B3']` (A1 form). The text you write becomes a value by the same rules as when the user types it on screen (D-4).

```pascal
Sheet.CellA1['A1'] := 'Item';         // text
Sheet.CellA1['B1'] := '12';           // becomes a number (12)
Sheet.CellA1['C1'] := '2026/12/1';    // becomes a date (number 46357), and a date format is applied
Sheet.CellA1['D1'] := '=B1*2';        // a formula. Calculated at once, the result is 24
Sheet.CellA1['E1'] := '''090';        // with ' at the start, it stays text even if it looks like a number (090)
Sheet.Cell[0, 1] := 'apple';          // A2 (column 0, row 1)
Sheet.CellA1['B1'] := '';             // make it empty
```

- When you write a number too, pass it as text (`'12'`). Turn a numeric variable into text with `IntToStr(N)` or `FloatToStr(X)`.
- What you wrote **can be undone** (`Sheet.Undo`).
- Formulas that refer to the cell you wrote are recalculated automatically.

**The difference between `Cell[]` and `SetCell`**

| Way of writing | When to use | Difference |
|---|---|---|
| `Sheet.Cell[column, row] := text` | Usually | Treated as written by the application's code. The event `OnCellChange` is not raised. A formula with an error (`=1+`) is kept as it is, as text |
| `Sheet.SetCell(column, row, text)` | When you want to treat it the same as the user's typing | Raises `OnBeforeCellChange` and `OnCellChange`. A formula with an error is not written, and `OnFormulaError` is raised |

### 4.3 Reading a cell

How you read a cell depends on what you want.

| Way of writing | What it returns | When B1 has `12` typed and a thousands-separator format (`#,##0.00`) applied | When D1 has `=B1*2` typed |
|---|---|---|---|
| `Cell[column, row]`, `CellA1['B1']` | **The text as typed** (the text of the formula, for a formula) | `'12'` | `'=B1*2'` |
| `CellText(column, row)` | **The text as seen on screen** (text passed through the format. The result, for a formula) | `'12.00'` | `'24'` |
| `CellNum(column, row)` | **The number** (dates and times are serial values. Booleans are 1 or 0. A cell that is not a number is 0. The number of the result, for a formula) | `12` | `24` |
| `CellKind(column, row)` | **The kind of value** (`ckEmpty` to `ckError` of D-4) | `ckNumber` | `ckFormula` |
| `CellResultKind(column, row)` | The kind of the **result** of a formula (for a cell that is not a formula, the same as `CellKind`) | `ckNumber` | `ckNumber` |

```pascal
S := Sheet.CellA1['D1'];             // '=B1*2' (the text as typed)
T := Sheet.CellText(3, 0);            // '24' (the text as seen)
N := Sheet.CellNum(3, 0);             // 24 (the number)
if Sheet.CellKind(1, 0) = ckNumber then ...   // is B1 a number?
```

Use `CellNum` when you use it as a number in a calculation, `CellText` when you want to output the same text as on screen, and `Cell[]` (the text as typed) when you save it and restore it the same later.

### 4.4 Writing in bulk: the 3 "enclosures"

When you write many cells, enclose the writing in `Begin…`–`End…`. There are 3 enclosures, by purpose. Excel's VBA cannot undo what a macro changed. TCsheet can also undo what is written in code, so there are enclosures that specify "how to group the undo".

| Enclosure | Purpose | Undo | Calculation and redraw | When to use |
|---|---|---|---|---|
| `BeginGroup`–`EndGroup` | Make many changes **one operation** | One Undo reverts all the changes inside the enclosure | Once, at the end | One operation from the user's point of view, such as building a table with one button |
| `BeginImport`–`EndImport` | **Importing** a large amount of data | **Not recorded** (uses no memory). When started, the records so far are also discarded | At each write | Putting in tens of thousands of rows from a file or DB (an import is never undone) |
| `BeginUpdate`–`EndUpdate` | Stop **only the redrawing of the screen** | Unchanged (recorded one by one) | Redraw once at the end | Changing formats and so on in small pieces many times (corresponds to Excel's `ScreenUpdating = False`) |

```pascal
{ One operation from the user's point of view: one Undo reverts both }
Sheet.BeginGroup;
try
  Sheet.CellA1['A3'] := 'orange';
  Sheet.CellA1['B3'] := '24';
finally
  Sheet.EndGroup;
end;

{ Importing tens of thousands of rows: do not keep undo records }
Sheet.BeginImport;
try
  for R := 0 to 99999 do
    Sheet.Cell[0, R] := IntToStr(R + 1);
finally
  Sheet.EndImport;
end;
```

**Why it is written with `try`–`finally`**: if an exception occurs in the middle of an enclosure (for example, pointing outside the sheet), `EndGroup` is left uncalled, and all later operations stay "inside the enclosure". Written with `try`–`finally`, the `End…` inside `finally` is always called even if an exception occurs.

### 4.5 The used range and the size of the sheet

```pascal
R := Sheet.UsedRange;                // the smallest range that contains all cells with values or formats
for Rw := R.Row1 to R.Row2 do        // go around only the rows in use
  Memo1.Lines.Add(Sheet.CellText(0, Rw));

Sheet.SheetRowCount := 5000;          // the number of rows of the sheet (default 1000. Max 1,048,576)
Sheet.SheetColCount := 50;            // the number of columns of the sheet (default 26. Max 16,384)
```

Pointing outside the number of rows or columns of the sheet raises the exception `ECsRef`. Increase the number of rows before putting in a large table.

### 4.6 Adding, deleting and renaming sheets

```pascal
S2 := Book.AddSheet('Memo');          // add a sheet (with '' as the name, a name such as Sheet2 is used)
Book.RenameSheet(0, 'Sales');          // rename the 1st sheet (False if the name cannot be used)
Book.ActiveIndex := 1;                 // bring the 2nd sheet to the front
Book.MoveSheet(1, 0);                  // move the 2nd sheet to the head
Book.DeleteSheet(1);                   // delete the 2nd sheet (the last sheet cannot be deleted; False)
for I := 0 to Book.SheetCount - 1 do   // go around all the sheets
  ListBox1.Items.Add(Book.Sheets[I].SheetName);
```

A sheet name is up to 31 characters, and `\ / ? * [ ] :` cannot be used (the same as Excel). If you give the same name, ` (2)` is added.

## 5. Applying formats

### 5.1 Kinds of formats

A format decides how a cell looks. The value of the cell does not change (even if you apply a currency format to `12`, the value stays 12 and it looks like `¥12`). TCsheet's formats are the same as Excel's "Format Cells".

| Kind | What it decides | In Excel's window |
|---|---|---|
| Number format | How numbers and dates are shown (thousands separator, decimal places, currency, percent, shape of dates) | The "Number" tab |
| Font | Typeface, size, bold, italic, underline, strikethrough and color of the text | The "Font" tab |
| Alignment | Horizontal position (left, center, right), vertical position, wrapping, indent, shrink to fit | The "Alignment" tab |
| Fill | The color of the cell background | The "Fill" tab |
| Borders | The lines around the cell (type, color) | The "Border" tab |

Besides formats, there are settings that affect the look: column width, row height, merged cells, frozen rows and columns, and hiding (5.4).

### 5.2 Applying commonly used formats (the simple way of writing)

For commonly used formats, there are methods that apply them in one line. In every one, you pass the range as the first argument.

```pascal
{ Number format: make B2:B10 a thousands separator (1,234) }
Sheet.SetNumberFormat(Sheet.RangeOf('B2:B10'), ncNumber, '#,##0');

{ Number format: make C2:C10 the form "December 1, 2026" }
Sheet.SetNumberFormat(Sheet.RangeOf('C2:C10'), ncCustom, 'mmmm d, yyyy');

{ Font: make A1 Meiryo, 12 points, bold, white }
Sheet.SetFont(Sheet.RangeOf('A1'), 'Meiryo', 12, [fsBold], clWhite);

{ Fill: make the background of A1:D1 green (with clNone, no fill) }
Sheet.SetFill(Sheet.RangeOf('A1:D1'), $00467321);

{ Borders: a thin gray grid on A1:D10 }
Sheet.SetBorderPreset(Sheet.RangeOf('A1:D10'), bpAll, lsThin, clGray);
```

- The 3rd argument of **number format** is Excel's format code itself (`#,##0`, `0.0%`, `yyyy/m/d` and so on. The list is in R6). The 2nd argument (`ncNumber`, `ncDate`, `ncCustom` and so on) is a mark of which category to show as selected in the "Format Cells" window. If in doubt, `ncCustom` is fine.
- The 2nd argument of **borders** is where to draw the lines: `bpAll` (grid), `bpOutline` (outer frame), `bpTop`, `bpBottom`, `bpLeft`, `bpRight` (only that side), `bpNone` (erase). The 3rd is the type of line (`lsThin` thin, `lsMedium` medium, `lsThick` thick, `lsDouble` double, `lsDashed` dashed and so on).
- Every format **can be undone**.

### 5.3 Changing many items at once (ApplyStyle)

When you change many items at once (make it bold, change the color, center it, ...), use `ApplyStyle`.

In Excel's VBA, you write the items one by one, such as `Range("A1").Font.Bold = True`. In TCsheet, you pass **"the list of items to change" and "their values" together in one container (`TCsStylePatch`)**. This is because the cells in a range each have different formats. Only the items in the list change, and the other items (such as the font size) stay as the current value of each cell.

```pascal
var
  P: TCsStylePatch;
begin
  P := CsPatch([spBold, spFontColor, spFill, spHAlign]);   // the list of items to change: bold, text color, fill, horizontal alignment
  P.Style.Bold := True;                                    // each value
  P.Style.FontColor := clWhite;
  P.Style.FillColor := $00467321;
  P.Style.HAlign := haCenter;
  Sheet.ApplyStyle(Sheet.RangeOf('A1:D1'), P);             // apply to A1:D1 (can be undone)
end;
```

The correspondence between the names of the items (such as `spBold`) and the names inside `Style` (such as `Bold`) is in `TCsStyle` and `TCsStylePatch` in R1.

### 5.4 Column width, row height, merging, freezing and hiding

```pascal
Sheet.ColWidths[0] := 120;                    // the width of column A (pixels; the value at 100% zoom)
Sheet.RowHeights[0] := 28;                    // the height of row 1 (pixels)
Sheet.AutoFitCol(1);                          // fit the width of column B to its content
Sheet.MergeCells(Sheet.RangeOf('A1:D1'));     // make A1:D1 one cell (the value and format are those of A1)
Sheet.FrozenRows := 1;                        // freeze row 1 (the header stays even when you scroll down)
Sheet.HideCols(Sheet.RangeOf('E:F'));         // hide columns E and F (return them with ShowCols)
```

### 5.5 Reading and clearing formats

```pascal
St := Sheet.StyleAt(0, 0);                    // the current format of A1 (TCsStyle)
if St.Bold then ...                           // is it bold?
Fmt := St.NumFormat;                          // the format code of the number format

Sheet.ClearFormats(Sheet.RangeOf('A1:D10'));  // clear only the formats (keep the values)
Sheet.ClearContents(Sheet.RangeOf('A1:D10')); // clear only the values (keep the formats. The same as the Delete key)
Sheet.ClearAll(Sheet.RangeOf('A1:D10'));      // clear both, and the comments
```

A format applied to a whole column or row (`'A:A'`, `'3:5'`) is also applied to cells written later in that column or row (the same as Excel).

### 5.6 Conditional formatting

Conditional formatting is a format that changes the look according to the value of the cell (for example, red text if greater than 100, yellow for the top 10). You make a "rule" and add it to the sheet.

```pascal
var
  Rule: TCsCondRule;
begin
  Rule := CsCondRule(cfCellIs, Sheet.RangeOf('B2:B100'));   // a "cell value" rule, on B2:B100
  Rule.Op := coGreater;                                     // "greater than"
  Rule.F1 := '100';                                         // the value to compare (in the form of a formula; no = is attached)
  Rule.Format := CsPatch([spFontColor]);                    // the items of the format to change when it matches (the same form as 5.3)
  Rule.Format.Style.FontColor := clRed;                     // make the text red
  Sheet.AddCondRule(Rule);                                  // add it (can be undone)
end;
```

The kinds of rules are: cell value, formula, top and bottom, above and below average, duplicate and unique, contains text, blanks, errors, color scale, data bar and icon set ("Conditional formatting" in R2). From the screen, you can add them with "Conditional Formatting" in the button row.

## 6. Working on ranges (insert, sort, copy, and so on)

Every operation in this chapter works the same as the menus and keys on screen, and **can be undone**.

### 6.1 Inserting and deleting rows, columns and cells

```pascal
Sheet.InsertCells(Sheet.RangeOf('2:2'), shEntireRow);    // insert 1 row before row 2
Sheet.InsertCells(Sheet.RangeOf('2:4'), shEntireRow);    // insert 3 rows before row 2
Sheet.DeleteCells(Sheet.RangeOf('B:B'), shEntireCol);    // delete column B
Sheet.InsertCells(Sheet.RangeOf('B2:C3'), shDown);       // insert cells at B2:C3 and shift the original cells down
```

The 2nd argument is how to shift: `shEntireRow` (the whole row), `shEntireCol` (the whole column), `shDown` (shift down), `shRight` (shift right).

- The addresses in formulas are fixed automatically (a formula that referred to B5 refers to B6 when a row is added above).
- When a cell with a value would be pushed past the end of the sheet, it returns `False` and does nothing.

### 6.2 Sorting

**With one key**, use `Sort`.

```pascal
{ Sort A1:C100 by column B in ascending order. Row 1 is a header, so do not move it }
Sheet.Sort(Sheet.RangeOf('A1:C100'), 1, True, True);
```

| Argument | Meaning |
|---|---|
| 1st | The range to sort |
| 2nd | The key column. **The number of the column in the sheet** (column A is 0, column B is 1). It must be a column inside the range |
| 3rd | `True` for ascending (small first), `False` for descending (large first) |
| 4th | If `True`, the 1st row of the range is treated as a header and is not sorted |

**With two or more keys** (such as "column B ascending, and for ties column C descending"), use `SortEx`. Pascal has no "named arguments", so the list of keys and the settings are built with two functions and passed.

- `CsSortSpec(column, ascending)`: makes one key (the column number and the direction).
- `CsSortOptions([key, key, …], hasHeader)`: gathers the list of keys and the settings.

```pascal
{ Sort A1:C100 by column B ascending, and for ties column C descending. Row 1 is a header }
Sheet.SortEx(Sheet.RangeOf('A1:C100'),
  CsSortOptions([CsSortSpec(1, True), CsSortSpec(2, False)], True));
```

- The sort is stable (rows with the same key stay in their original order).
- The order is, ascending, "numbers → text → booleans → errors". Empty cells come last in both ascending and descending order (the same as Excel).
- If you set the 3rd argument of `CsSortOptions` to `True`, upper and lower case are distinguished. If you set the 4th to `True`, columns are sorted from left to right (the key is a row number).
- If the range has merged cells, the exception `ECsSort` is raised.
- The addresses in formulas move together with the rows.

### 6.3 Copy, paste and fill

```pascal
Sheet.SelectA1('A1:B5');                     // select a range
Sheet.Copy;                                  // copy (the same as Ctrl+C)
Sheet.SelectA1('D1');
Sheet.Paste;                                 // paste (values, formulas and formats. The same as Ctrl+V)
Sheet.Paste(pmValues);                       // paste only the values (formulas become their result values)

Sheet.FillDown(Sheet.RangeOf('B1:B100'));    // copy the content and format of B1 to B2:B100 (the same as Ctrl+D)
Sheet.AutoFill(Sheet.RangeOf('A1:A2'), Sheet.RangeOf('A1:A20'));   // continue the sequence of A1 and A2 (1, 2) to A20 (3, 4, 5…)
```

- Copy and paste go through the clipboard. Between TCsheets the formats are copied too; with other applications (Excel, Notepad) the exchange is tab-separated text.
- When you copy a formula, addresses without `$` are adjusted by the amount of the shift (the same as Excel).
- `AutoFill` is the same as dragging the fill handle on screen (the small square at the bottom right of the selected range). Numbers increase by the same step, dates by 1 day, and "Mon, Tue…" and "Jan, Feb…" advance to the next name.

To make a series with detailed settings ("from 1 by 2 up to 100", "the 1st of every month" and so on), use `FillSeries` (the same as Excel's "Home → Fill → Series").

```pascal
Opt := Sheet.SeriesDefaults(Sheet.RangeOf('C1:C12'));   // get the screen's default settings
Opt.SeriesType := stDate;                                // dates
Opt.DateUnit := duMonth;                                 // by 1 month
Sheet.FillSeries(Sheet.RangeOf('C1:C12'), Opt);          // from the date in C1 to C12
```

### 6.4 Find and replace

```pascal
if Sheet.Find('apple', [], Point(0, 0)) then           // search from A1. If found, select that cell and return True
  ShowMessage(Sheet.ColName(Sheet.ActiveCol) + IntToStr(Sheet.ActiveRow + 1));
Sheet.FindNext('apple', []);                            // find the next (False if not found)

N := Sheet.ReplaceAll('Inc.', 'Co.', []);               // replace all, and return the number replaced
```

The 2nd argument is the settings of the search: `cfMatchCase` (distinguish upper and lower case), `cfWholeCell` (the whole cell is the same), `cfRegExp` (regular expression), `cfInDisplay` (search by the text as seen). `[]` means no settings.

### 6.5 Undo and redo

```pascal
if Sheet.CanUndo then Sheet.Undo;       // undo (the same as Ctrl+Z)
if Sheet.CanRedo then Sheet.Redo;       // redo (the same as Ctrl+Y)
Sheet.UndoLimit := 50;                  // the number of undo steps (default 100. 0 means do not record)
Sheet.ClearUndo;                        // discard all the records
```

The undo records are kept per sheet.

### 6.6 Comments, hyperlinks, images and rich text

```pascal
Sheet.SetComment(1, 1, 'Unit price excludes tax');      // a comment on B2 (Excel's note). '' deletes it
Sheet.SetHyperlink(0, 5, 'https://example.com');        // a link on A6. Opens when the cell is clicked
Sheet.SetHyperlink(0, 6, '#Sheet2!B3');                  // a link to a place in the book
Sheet.AddImageFile('logo.png', 3, 1);                   // an image at the position of D2 (png, jpeg, gif, bmp)
Sheet.PasteImage;                                       // paste the image on the clipboard (the same as Ctrl+V. True if pasted)
```

**Rich text** is a single cell in which the format changes character by character (only "Important" in red bold, and so on). You pass the parts to format (from which character, how many characters) as a "sequence".

```pascal
var
  Runs: TCsRichRuns;
begin
  SetLength(Runs, 1);
  Runs[0] := CsRichFontRun(0, 9, True, False, clRed);   // 9 characters from character 0: bold, not italic, red
  Sheet.SetRichText(0, 0, 'Important notice', Runs);     // write to A1 (only "Important" in red bold)
end;
```

### 6.7 Protection and hiding sheets

**Sheet protection** prevents the user from changing any cell except the ones you decide (the same as Excel's "Protect Sheet"). Cells have a "locked" mark, and at first all cells are locked. When you protect, locked cells can no longer be changed. So unlock only the cells you want people to enter, and then protect.

```pascal
Sheet.SetCellsLocked(Sheet.RangeOf('B2:B10'), False);   // make only B2:B10 enterable (unlock)
Sheet.ProtectSheet('pw');                               // protect with the password 'pw'
Sheet.UnprotectSheet('pw');                             // remove the protection
```

Even when protected, writing from code is not stopped. Only operations on the screen are stopped.

**Hiding sheets** and **book protection** are on the book (TCsheetBook).

```pascal
Book.HideSheet(1);                     // hide the 2nd sheet (it does not appear in the tabs)
Book.UnhideSheet(1);                   // show it again
Book.ProtectBook('pw');                // stop adding, deleting, renaming and reordering sheets
```

### 6.8 Stopping and checking input on the screen

```pascal
Sheet.ReadOnly := True;                 // stop input, paste and delete from the screen (copy and find still work)
Sheet.OnBeforeCellChange := @CheckCell; // called at every input. If you set Allow := False, that cell is not changed
```

```pascal
procedure TForm1.CheckCell(Sender: TObject; ACol, ARow: Integer; const ANewText: string; var Allow: Boolean);
begin
  if (ACol = 1) and (StrToIntDef(ANewText, -1) < 0) then   // column B accepts only integers of 0 or more
  begin
    ShowMessage('Enter an integer of 0 or more');
    Allow := False;
  end;
end;
```

## 7. Reading and saving files

### 7.1 Formats and how to choose

| Format | Extension | Unit of reading and writing | When to use |
|---|---|---|---|
| Own format | `.cxls` | All the sheets | Save what you made in TCsheet as it is and open it later. **There is nothing it cannot hold** |
| Excel | `.xlsx` | All the sheets | Exchange with people who use Excel |
| Excel 97–2003 | `.xls` | All the sheets | Exchange with old Excel (up to 65536 rows and 256 columns) |
| LibreOffice Calc | `.ods` | All the sheets | Exchange with people who use LibreOffice |
| CSV | `.csv` | One sheet | Exchange only data with other programs or a DB (no formats) |
| HTML | `.html` | Write: one sheet. Read: a sheet per table | Put out on a Web page, or take in a table from the Web |
| Markdown, Wiki | `.md`, `.wiki` | Write: one sheet. Read: a sheet per table | Paste a table into a document |

**The own format .cxls** is a form with the content made binary and compressed. Numbers are restored bit for bit, and the same file can be read and written on both Windows and Linux. When a file is cut off in the middle or broken, it is found at reading and becomes the exception `ECsFormat` (the sheet stays as it was before reading).

**Saving and reading files decide the format by the extension** (`SaveToFile`, `LoadFromFile`; upper and lower case do not matter). Anything other than the extensions in the table above (`.htm` and `.markdown` are also accepted) raises the exception `ECsFormat`. A file whose extension and content differ (a different file just named `.xlsx`) raises `ECsFormat` at reading. When saving to and reading from a stream, the form is always `.cxls`.

For things TCsheet cannot hold in xlsx and the like (macros, SmartArt, shapes, charts and so on), they are dropped at reading, and the "report" tells what was dropped (7.3). The detailed differences by format are in R8.

### 7.2 Saving

Saving the whole book is a method of the book (TCsheetBook). `SaveToFile` decides the format by the extension.

```pascal
Book.SaveToFile('C:\data\book.cxls');      // own format
Book.SaveToFile('C:\data\book.xlsx');      // Excel
Book.SaveToFile('C:\data\book.ods');       // LibreOffice
```

`.csv`, `.html`, `.md` and `.wiki` write the current sheet only. `SaveToFile` of one sheet (TCsheet) handles only `.cxls` (as a book of one sheet) and `.csv`.

When you decide the format yourself or specify it in detail, the methods for each format (`SaveToXlsx`, `SaveToOds`, `SaveToXls`, `SaveToHtml` and so on) can also be used. When you need a report of what could not be written, use the form `SaveToFile(file, Report)` (the same form as reading in 7.3).

CSV is a method of one sheet. The 3rd argument is the character code (`ceUtf8Bom` is UTF-8 with BOM, which does not garble when opened in Excel. `ceCp932` is Shift_JIS).

```pascal
Sheet.SaveToCsv('C:\data\a.csv', Sheet.UsedRange, ceUtf8Bom);
```

When saving to a stream, the form is also .cxls.

```pascal
Book.SaveToStream(Stream);                 // .cxls
```

After saving, `Sheet.Modified` (whether it was changed) becomes `False`. Use it when you ask "Save?" before closing.

### 7.3 Reading

```pascal
Book.LoadFromFile('C:\data\book.cxls');    // own format (decided by the extension)
Book.LoadFromFile('C:\data\book.xlsx');    // Excel
```

`.csv` is read into the current sheet from A1, and `.html`, `.md` and `.wiki` are read into one sheet per table. The methods for each format such as xlsx, ods, xls and html (`LoadFromXlsx` and so on) can also be used as they are.

**When you want to know what was dropped in reading**, use the form that receives a report (`Report`) (`.cxls` and `.csv` drop nothing, so `Report` is `nil`. `Free` can be used on `nil` too).

```pascal
var
  Report: TCsXlsxReport;
begin
  Book.LoadFromFile('C:\data\book.xlsx', Report);   // after reading, a Report is made and returned
  try
    if Report.Count > 0 then
      ShowMessage('What could not be read:' + LineEnding + Report.Text);   // e.g. "Sheet1 chart 2"
  finally
    Report.Free;                                     // the receiver frees the Report
  end;
end;
```

**Why `try`–`finally`**: `Report` is an object made and handed over by the reading method. If the receiver does not release it with `Free`, the memory remains. It is written with `try`–`finally` so that it is always released even if an exception occurs in the middle, in `ShowMessage` and so on.

**Failure of reading**: if the file format is invalid (broken, or a different format), the exception `ECsFormat` is raised. The content of the sheet then stays as it was before reading. If the file does not exist or cannot be opened, it is a Lazarus exception (`EFOpenError` and so on).

```pascal
try
  Book.LoadFromFile(OpenDialog1.FileName);
except
  on E: ECsFormat do ShowMessage('This file cannot be read: ' + E.Message);
end;
```

Reading a CSV puts it into one sheet from the cell you specify. The character code is detected automatically (UTF-8 if there is a BOM; if not, it checks whether it is valid as UTF-8, and if not, Shift_JIS).

```pascal
Lost := Sheet.LoadFromCsv('C:\data\a.csv', 0, 0, ceAuto);   // read from A1. Returns the number of values dropped because they did not fit in the sheet
```

After reading, the undo records are empty and `Modified` is `False`.

## 8. Using formulas

### 8.1 What a formula is and how to enter one

A formula calculates using the values of other cells. If you put **text that starts with `=`** into a cell, it becomes a formula. The cell shows the result of the calculation, and when the value of a referenced cell changes, the result changes automatically.

On screen, select the cell and type the same as in Excel (type `=B2*C2` and press Enter). In code, write the text of the formula into the cell.

```pascal
Sheet.CellA1['B2'] := '120';             // unit price
Sheet.CellA1['C2'] := '3';               // quantity
Sheet.CellA1['D2'] := '=B2*C2';          // amount: the result is 360
Sheet.CellA1['D10'] := '=SUM(D2:D9)';    // total
```

Reading the result is the same as 4.3. `Cell[]` returns the text of the formula (`=B2*C2`), `CellText` the look of the result (`360`), and `CellNum` the number of the result (360).

### 8.2 How to write cell references

In a formula, you write cells by address (A1 form).

| How to write | Meaning | Example |
|---|---|---|
| `B2` | One cell | `=B2*2` |
| `B2:D5` | A range (top left:bottom right) | `=SUM(B2:D5)` |
| `B:B` | The whole of column B | `=SUM(B:B)` |
| `2:2` | The whole of row 2 | `=SUM(2:2)` |
| `$B$2` | Absolute reference (does not shift when copied) | `=C2*$B$1` (such as a tax-rate cell) |
| `$B2`, `B$2` | Fix only the column, or only the row | A multiplication table and so on |
| `Sheet2!B2` | A cell on another sheet | `=Sheet2!B2*2` |
| `'Sales Table'!B2` | A sheet whose name has spaces or symbols (enclose in `'`) | `='Sales Table'!B2` |
| `Sales` | A defined name (8.7) | `=SUM(Sales)` |
| `A1#` | The whole range that the formula in A1 spilled (8.6) | `=SUM(A1#)` |

**Relative and absolute references**: when you copy (fill) a formula, addresses without `$` change by the amount of the shift. Copying `=B2*C2` in D2 to D3 gives `=B3*C3`. The parts with `$` do not change.

### 8.3 Operators

| Operator | Meaning | Example | Result |
|---|---|---|---|
| `+` `-` `*` `/` | Add, subtract, multiply, divide | `=10/4` | 2.5 |
| `^` | Power | `=2^10` | 1024 |
| `%` | Percent (divide by 100) | `=200*5%` | 10 |
| `&` | Join text | `="Tok"&"yo"` | Tokyo |
| `=` `<>` | Equal, not equal | `=A1=10` | TRUE or FALSE |
| `<` `<=` `>` `>=` | Comparison of size | `=A1>=60` | TRUE or FALSE |

The order of calculation is the same as Excel: ① the sign `-` → ② `%` → ③ `^` → ④ `*` `/` → ⑤ `+` `-` → ⑥ `&` → ⑦ comparison. What is inside parentheses `( )` comes first. `=-2^2` is 4 (the sign comes first), and `=2+3*4` is 14.

Enclose text in `"` (`="Hello"`). A `"` inside text is written as two, `""`.

### 8.4 Error values

When a formula cannot be calculated, the result is an error value. The error values are the same as Excel's.

| Error value | Meaning | Example |
|---|---|---|
| `#DIV/0!` | Divided by 0 | `=1/0` |
| `#VALUE!` | The kind of value is wrong (text where a number is needed) | `="a"+1` |
| `#REF!` | The reference is invalid (the referenced row or column was deleted) | `=#REF!*2` after a deletion |
| `#NAME?` | An unknown function or name | `=SUMM(A1:A3)` |
| `#N/A` | What was searched for is not found | `=VLOOKUP("none",A1:B5,2,FALSE)` |
| `#NUM!` | The number is out of range | `=SQRT(-1)` |
| `#NULL!` | The ranges do not intersect | |
| `#SPILL!` | The cells where the result would spread are not empty (8.6) | |
| `#CALC!` | It cannot be calculated (nothing matches in `FILTER`, and so on) | |

To turn an error into another value, use `IFERROR`: `=IFERROR(B2/C2,0)` (0 if an error).

### 8.5 How to use functions

A function does a fixed calculation. It is written in the form **`name(argument, argument, …)`**. An argument is a value passed to the function (a number, text, a cell, a range, another formula), separated by `,` (comma). An argument written in `[ ]` can be omitted.

```
=SUM(B2:B10)                         … the sum of B2 to B10
=ROUND(B2*1.1, 0)                    … 1.1 times B2, rounded to 0 decimal places
=IF(B2>=60, "Pass", "Fail")          … "Pass" if B2 is 60 or more
=VLOOKUP(A2, Products!A:C, 3, FALSE) … look up the value of A2 in column A of the Products sheet, and return the 3rd column
```

There are a little over 360 functions. The full list (by category, an alphabetical index, examples of use, differences from Excel) is in **`TCsFormula_Functions.md`**. Here are the commonly used ones, by category.

**Sums and number calculations**

| Function | What it does | Example | Result |
|---|---|---|---|
| `SUM(range, …)` | Sum | `=SUM(1,2,3)` | 6 |
| `AVERAGE(range, …)` | Average | `=AVERAGE(2,4,9)` | 5 |
| `MAX`, `MIN` | Maximum, minimum | `=MAX(3,8,5)` | 8 |
| `COUNT(range)`, `COUNTA(range)` | Number of number cells, number of non-empty cells | `=COUNT(A1:A10)` | |
| `ROUND(number, digits)`, `ROUNDUP`, `ROUNDDOWN` | Round, round up, round down | `=ROUND(3.456,1)` | 3.5 |
| `INT(number)`, `MOD(number, divisor)` | Make an integer (toward the smaller), the remainder after dividing | `=MOD(10,3)` | 1 |
| `ABS(number)`, `SQRT(number)` | Absolute value, square root | `=SQRT(16)` | 4 |

**Totals by condition**

| Function | What it does | Example |
|---|---|---|
| `SUMIF(range, condition, [sum range])` | Sum of those that meet the condition | `=SUMIF(A:A,"Tokyo",C:C)` (the sum of column C for rows where column A is Tokyo) |
| `COUNTIF(range, condition)` | Number of cells that meet the condition | `=COUNTIF(B:B,">=60")` (the count of 60 or more) |
| `AVERAGEIF(range, condition, [average range])` | Average of those that meet the condition | `=AVERAGEIF(A:A,"Tokyo",C:C)` |
| `SUMIFS(sum range, range1, condition1, range2, condition2, …)` | Several conditions | `=SUMIFS(C:C,A:A,"Tokyo",B:B,">=100")` |
| `COUNTIFS`, `MAXIFS`, `MINIFS` | Likewise, count, maximum, minimum | |

How to write conditions: `"Tokyo"` (equal), `">=60"`, `"<>0"` (not 0), `"*Store"` (ends with Store. `*` is any number of characters, `?` is one character), `">"&B1` (greater than B1).

**Branching**

| Function | What it does | Example |
|---|---|---|
| `IF(condition, if true, [if false])` | Split in two by a condition | `=IF(B2>=60,"Pass","Fail")` |
| `IFS(condition1, value1, condition2, value2, …)` | Split into several | `=IFS(B2>=80,"A",B2>=60,"B",TRUE,"C")` |
| `AND(…)`, `OR(…)`, `NOT(…)` | And, or, not | `=IF(AND(B2>=60,C2>=60),"Pass","")` |
| `IFERROR(value, if error)` | Another value if an error | `=IFERROR(B2/C2,0)` |
| `SWITCH(value, candidate1, result1, …, [if none])` | Split by value | `=SWITCH(A2,1,"Small",2,"Medium","Large")` |

**Looking up from a table**

| Function | What it does | Example |
|---|---|---|
| `VLOOKUP(lookup value, table, column number, FALSE)` | Look up in the left column of the table and return the specified column of the same row | `=VLOOKUP(A2,Products!A:C,3,FALSE)` |
| `XLOOKUP(lookup value, lookup range, return range, [if not found])` | Look up in the lookup range and return the same position in the return range (it can also return a column to the left) | `=XLOOKUP(A2,Products!B:B,Products!A:A,"None")` |
| `MATCH(lookup value, range, 0)` | The position in the range | `=MATCH("apple",A2:A10,0)` |
| `INDEX(range, row, [column])` | The value at the specified position of the range | `=INDEX(C2:C10,MATCH("apple",A2:A10,0))` |

With the 4th argument of `VLOOKUP` as `FALSE`, it looks for an exact match (this is what you normally use).

**Text**

| Function | What it does | Example | Result |
|---|---|---|---|
| `LEFT(text, count)`, `RIGHT`, `MID(text, position, count)` | Take out from the left, from the right, from the middle | `=LEFT("Tokyo-to",5)` | Tokyo |
| `LEN(text)` | The number of characters | `=LEN("apple")` | 5 |
| `TRIM(text)` | Remove spaces at both ends and repeated spaces | `=TRIM(" a  b ")` | a b |
| `SUBSTITUTE(text, old, new)` | Replace | `=SUBSTITUTE("2026/12/1","/","-")` | 2026-12-1 |
| `TEXT(value, format)` | Turn a number into text passed through a format | `=TEXT(1234.5,"#,##0")` | 1,235 |
| `TEXTJOIN(delimiter, skip empties, range)` | Join with a delimiter | `=TEXTJOIN(", ",TRUE,A1:A3)` | |
| `FIND(search, text)`, `SEARCH` | The position of the character (SEARCH does not distinguish case) | `=FIND("o","Tokyo")` | 2 |

**Dates and times** (dates are held as numbers. D-5)

| Function | What it does | Example | Result |
|---|---|---|---|
| `TODAY()`, `NOW()` | Today's date, the current date and time | `=TODAY()` | |
| `DATE(year, month, day)` | Make a date | `=DATE(2026,12,1)` | 46357 (2026/12/1 with a date format) |
| `YEAR`, `MONTH`, `DAY(date)` | Take out the year, month, day | `=MONTH(DATE(2026,12,1))` | 12 |
| `WEEKDAY(date)` | The number of the day of the week (Sunday 1 to Saturday 7) | | |
| `EDATE(date, months)`, `EOMONTH(date, months)` | The same day some months later, the end of the month | `=EOMONTH(DATE(2026,2,1),0)` | 46081 (2026/2/28) |
| `DATEDIF(start, end, "Y")` | The period ("Y" years, "M" months, "D" days) | Calculating age and so on | |
| `NETWORKDAYS(start, end)` | The number of days excluding Saturdays and Sundays | | |

The result of a formula does not get a format automatically. `=DATE(2026,12,1)` shows 46357. To show it as a date, set the number format of the cell to `yyyy/m/d` or the like, or write `=TEXT(DATE(2026,12,1),"yyyy/m/d")`.

**Other categories**: statistics (`MEDIAN`, `STDEV`, `RANK`, `LARGE` and so on), financial (`PMT`, `NPV` and so on), information (`ISNUMBER`, `ISBLANK` and so on), totals of only what is displayed (`SUBTOTAL`, `AGGREGATE`; hidden rows are excluded), random numbers (`RAND`, `RANDBETWEEN`), making references (`INDIRECT`, `OFFSET`), LAMBDA (making your own functions). For how to use them, see `TCsFormula_Functions.md`.

### 8.6 Formulas whose result spreads over several cells (arrays and spilling)

A formula that returns several values has its result **spread to the cells on the right and below** (the same as Excel 365's "spill").

```
=SEQUENCE(5) in A1                 … 1, 2, 3, 4, 5 go into A1:A5
=SORT(A2:A100) in C1               … the result of sorting A2:A100 spreads down from C1
=FILTER(A2:B100,B2:B100>=60) in E1 … only the rows where column B is 60 or more spread from E1
=UNIQUE(A2:A100) in G1             … the values with duplicates removed spread
=B2:B10*C2:C10                     … the result of row-by-row multiplication spreads
=SUM(B2:B10*C2:C10)                … multiply row by row and sum (one value)
```

- The cells it spread into have no formula. The formula is only in the first cell (A1 in the example).
- If there is a cell with a value in the place it would spread to, the formula cell becomes `#SPILL!`. Make that cell empty and it spreads again.
- Writing `A1#` points to the whole range that the formula in A1 spread (`=SUM(A1#)`).
- Functions that spread: `SEQUENCE`, `SORT`, `SORTBY`, `FILTER`, `UNIQUE`, `TRANSPOSE`, `RANDARRAY`, `HSTACK`, `VSTACK`, `TAKE`, `DROP` and so on.

### 8.7 Defined names

If you give a name to a cell or range, you can use the name instead of the address in formulas. Formulas become easier to read, and even if the range changes, you only need to fix the definition of the name.

```pascal
Book.DefineName('TaxRate', '=0.1');                    // a name for a value
Book.DefineName('Sales', '=Sheet1!$B$2:$B$100');       // a name for a range
Sheet.CellA1['D1'] := '=SUM(Sales)*(1+TaxRate)';       // use the names
```

On screen, select a range, type a name in the left of the formula bar (the name box) and press Enter to make it the name of that range. The rules for names (the start is a letter or `_`, the form of an address such as `A1` cannot be used, and so on) are the same as Excel.

### 8.8 How calculation works

- **Automatic calculation** (default): when you change a cell, only the formulas that refer to that cell are recalculated at once.
- **Manual calculation**: with `Sheet.CalcMode := cmManual;` (to use `cmManual` and `cmAuto`, add `uCsfEngine` to `uses`), formulas that refer to a changed cell are not calculated (only the cell of the formula you entered is calculated at that time). They are calculated when you call `Sheet.Calculate`. Use it when you want to calculate only once after writing a lot in a large table.
- **Recalculating everything**: `Sheet.CalculateFull` recalculates all the formulas.
- **Circular references** (a formula refers to itself, directly or indirectly. For example `=A1+1` in A1): the result is 0 and the event `OnCircularReference` occurs. On screen, a notice appears.
- **Functions recalculated every time** (volatile): `TODAY`, `NOW`, `RAND`, `INDIRECT` and `OFFSET` are recalculated whenever anything is calculated (the same as Excel).

### 8.9 Formula mistakes and automatic fixing of addresses

**Mistakes in how a formula is written** (a formula that is not finished such as `=1+`, mismatched parentheses, a wrong number of function arguments) cannot be put into a cell.

- On screen, a notice is shown and the input continues (fix it and press Enter, or press Esc to cancel).
- `SetCell` in code leaves the cell unchanged and raises the event `OnFormulaError`.
- When written with `Cell[]`, even a formula with a mistake is kept as text (to keep a formula read from a file as it is). Whether the formula is in a form that can be calculated can be checked with `CellFormulaOk(column, row)`.

**Automatic fixing of addresses**: when you change the shape of the table, the addresses in formulas are fixed the same as Excel.

| Operation | Addresses in formulas |
|---|---|
| Insert and delete rows and columns | When the referenced cell moves, the address moves too. A reference to a deleted cell is `#REF!` |
| Copy and paste, fill | Addresses without `$` change by the amount of the shift (8.2) |
| Cut and paste | A reference to a moved cell changes to where it moved |
| Sort | The formula moves together with the row, and the addresses are fixed together |
| Rename a sheet | `Sheet2!` in formulas on other sheets also becomes the new name |
| Delete a sheet | References to that sheet are `#REF!` |

In every case, when you undo, the formulas are restored too (renaming and deleting a sheet cannot be undone). References are not fixed when cutting and pasting to another sheet.

### 8.10 Adding your own functions

You can add functions only for your application (for example, your company's tax calculation). An added function can be used in a cell's formula such as `=MYTAX(B2)`.

```pascal
uses uCsfEval, uCsfTypes;          // the units needed to make a function

{ A function that takes one argument (an amount) and returns the amount with 10% tax added. Write it outside the form (in the unit) }
function MyTax(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);     // take argument 0 as a number. If it cannot be a number, return that error
  Result := CsfNumberValue(Round(X * 1.1));     // return the number of the result
end;

{ Register it in the form's OnCreate and so on }
Sheet.Engine.Registry.RegisterFunction('MYTAX', 1, 1, @MyTax);   // name, minimum and maximum number of arguments, function
```

- How to take arguments: `Ctx.Num(i, X)` (number), `Ctx.Text(i, S)` (text), `Ctx.Bool(i, B)` (boolean). `i` is counted from 0. The number of arguments is `Ctx.ArgCount`.
- How to make the result: `CsfNumberValue(number)`, `CsfTextValue(text)`, `CsfErr(ecValue)` (an error).
- The sheets in a TCsheetBook share the calculation mechanism (`Engine`). If you register on one sheet, it can be used on all the sheets.
- A formula entered before registering stays `#NAME?`. Register before entering formulas.

### 8.11 Differences from Excel

The results are made to be the same as Excel, and have been checked against Excel 2021 (Japanese version). Functions with differences are written at the end of each category in `TCsFormula_Functions.md`, with the classes **[Specification] [Limitation] [Cannot be matched] [Unconfirmed]**. The comparison table with Excel's functions (has / does not have) and the differences in how formulas are written are in Chapter 5 of the specification `TCsheet_Spec.md`.

If you write a function that TCsheet does **not** have in a formula, it becomes `#NAME?`. For a formula read from an xlsx, the result that Excel saved is shown (when other cells are changed and it is recalculated, it becomes `#NAME?`).

## 9. Changing the components to suit your application (buttons, menus, events)

The screen of TCsheetBook (button row, right-click menu, status bar) can be used as it is. This chapter is about how to **add to the screen to suit the application's work, and process in response to input**. For example, adding a "Output in the company format" button, or showing an explanation in a field below every time a cell is selected.

### 9.1 Adding the application's buttons to the button row

The button row (TCsheetToolbar) arranges the buttons divided into "groups". When the width is not enough, it wraps by group. The application's buttons are added by making a new group and adding them there.

```pascal
var
  G: Integer;
begin
  G := Book.Toolbar.AddGroup;                                        // a new group (added at the right end)
  Book.Toolbar.AddButton(G, 'Output', 'Output in the company format', @OutClick, 40); // group, button text, hint, handler when pressed, width (px)
end;

procedure TForm1.OutClick(Sender: TObject);
begin
  // the application's processing
end;
```

- `AddButton` returns the button made (`TSpeedButton`). Whether it is usable (`Enabled`) is decided by the application.
- A built-in button can be obtained by command (R5) such as `Book.Toolbar.ButtonOf(cmBold)`. To hide it, `Visible := False`.
- When you placed the components separately as in 3.2, use the button row you placed on the form instead of `Book.Toolbar`.

### 9.2 Adding items to the right-click menu

When you right-click a cell, a menu (cut, copy, paste, insert, ...) appears. The event `OnCellMenuPopup` is called **just before the menu appears**. If you add or remove items here, you can make a menu that suits the cell at that moment.

```pascal
{ It is an event per sheet, so attach it to all the sheets (also when a sheet is added: OnSheetAdded in 9.4) }
for I := 0 to Book.SheetCount - 1 do
  Book.Sheets[I].OnCellMenuPopup := @AppMenu;

procedure TForm1.AppMenu(Sender: TObject; AMenu: TPopupMenu);
var
  It: TMenuItem;
begin
  It := TMenuItem.Create(AMenu);     // the menu owns it (do not free it)
  It.Caption := 'Detailed product information';
  It.OnClick := @DetailClick;
  AMenu.Items.Add(It);
end;
```

- A right-click on a header (A, B… for columns, the numbers for rows) is `OnHeaderMenuPopup(Sender, menu, isColumn)`.
- To use only the application's menu without the built-in menu, put the application's menu into the sheet's `PopupMenu` (this takes priority). To show no menu, `CellMenu := False` and `HeaderMenu := False`.

### 9.3 Adding the application's display to the status bar

The status bar (the strip at the bottom) shows a state such as "Ready" on the left, and the sum of the selected range and so on on the right. You can add the application's display.

```pascal
Info := Book.StatusBar.AddPanel(160);       // a panel 160 px wide. A TLabel is returned
Info.Caption := 'Person in charge: not selected';
Book.StatusBar.ReadyText := 'Waiting';      // change the text "Ready"
```

### 9.4 Receiving the user's operations with events

An event is a mechanism for **calling the application's processing when the user does something**. There are two owners.

| Owner | What it receives | How to choose |
|---|---|---|
| `OnSelectionChange`, `OnCellsChanged`, `OnRangeChanged`, `OnEditBegin`, `OnEditEnd` of TCsheetBook | Receives the changes of **any sheet**. That sheet comes in the argument | When doing the same processing on all the sheets (usually this one) |
| `OnCellChange`, `OnBeforeCellChange` and so on of TCsheet | Only the changes of that sheet | When processing differently by sheet, or stopping input |

```pascal
Book.OnSelectionChange := @AppSel;

procedure TForm1.AppSel(Sender: TObject; ASheet: TCsheet);
begin
  // show the address of the selected cell in the field of 9.3
  Info.Caption := ASheet.SheetName + ': ' + ASheet.ColName(ASheet.ActiveCol) + IntToStr(ASheet.ActiveRow + 1);
end;
```

**Receiving the range of changed cells** (`OnRangeChanged`): the event corresponding to Excel's `Worksheet_Change(Target)`. For the cells whose value or format changed by one operation (typing, paste, clear, format, insert and delete, sort, undo, redo), it notifies the enclosing range **only once, at the end of the operation**. Even pasting 100,000 cells gives one. If the value was the same and did not change, it does not come.

```pascal
Book.OnRangeChanged := @AppRange;

procedure TForm1.AppRange(Sender: TObject; ASheet: TCsheet; const ARange: TCsRange);
begin
  // for example: mark the rows of the changed range as "edited", or recalculate a total
  Info.Caption := Format('%s: rows %d to %d changed', [ASheet.SheetName, ARange.Row1 + 1, ARange.Row2 + 1]);
end;
```

- When written in code inside `BeginGroup`–`EndGroup` or `BeginImport`–`EndImport`, it also comes only once at the end.
- For inserting and deleting rows and columns, the range is the whole rows or whole columns.
- To know the latest range outside the event, read `Sheet.LastChangedRange`.

- The components (button row, formula bar and so on) receive notices by a different mechanism. Even if the application uses events, the behavior of the components does not change (they do not compete).
- When a sheet is added or deleted, it is `Book.OnSheetAdded` and `OnSheetDeleted`; when the current sheet changes, it is `OnActiveSheetChange`.
- The list of events is in R2 (TCsheet) and R3 (TCsheetBook). An example of stopping input is in 6.8.

### 9.5 Calling built-in operations from the application's menu

The button row, the right-click menu and the key operations all call the same "commands". To do the same operation from the application's main menu, call the command.

```pascal
Sheet.Execute(cmBold);                       // bold (the same as pressing the button)
MenuPaste.Enabled := Sheet.CommandEnabled(cmPaste);   // is it usable now?
MenuBold.Checked  := Sheet.CommandChecked(cmBold);    // is it in the pressed state?
```

Unlike writing `ApplyStyle` and so on yourself, a command also makes the same judgment as the button on screen, such as "if the active cell is bold, remove it; otherwise apply it". The list of commands is in R5.

### 9.6 Opening hyperlinks in the application

When you click a link cell, by default a browser or a file is opened. When the application opens it instead, receive it with `OnHyperlinkClick`.

```pascal
procedure TForm1.LinkClick(Sender: TObject; const ATarget: string; var Handled: Boolean);
begin
  if Pos('app:', ATarget) = 1 then
  begin
    OpenAppScreen(Copy(ATarget, 5, MaxInt));   // open a screen of the application
    Handled := True;                           // TCsheet does nothing
  end;
end;
```

### 9.7 Registering commands, and print settings (the sockets for plugging in components)

**What it is for**: print preview is made in a package separate from the main body (so that you can choose to include it or not). The main body has a "socket" for it. It can also be used to add commands the application made itself to the right-click menu and the button row.

**The idea**

- You can add commands to the right-click menu and the button row (`CsRegisterSheetCommand`). Per group (such as "Insert"), it becomes a child menu in the menu and one group in the button row. The button row reads the registrations when it is made, so register before the button row is made (in the initialization of a package, and so on).
- **Print settings** (paper, orientation, margins, scale, fit to pages, header and footer, page breaks, gridlines and so on) are held as data by the main body. Even without the printing components, it reads the settings of an xlsx and writes them back. The print area and the repeated titles are held, as in Excel, as names that belong to that sheet only, `_xlnm.Print_Area` and `_xlnm.Print_Titles` (they are fixed by inserting rows and so on).

**What to use** (by category, in alphabetical order)

| Category | Name | Description |
|---|---|---|
| Registration | `CsRegisterSheetCommand(group, name, hint, handler, enabled)` | Registers a command. Returns its number. If "enabled" is omitted, it is always usable |
| Printing | `PageSetup` | The print settings (`TCsPageSetup`). Changing it can be undone |
| Printing | `PrintArea`, `SetPrintArea` | The print area. If you pass `'A1:D20'`, it is arranged into the form `'Sheet1!$A$1:$D$20'` (for a sheet without a name, only the address). `''` clears it |
| Printing | `PrintTitles`, `SetPrintTitles` | The repeated titles (`'1:2'` or `'A:A'`; both with a comma) |
| Drawing target | `TCsPainter` | Rectangles, lines (arrowheads), polygons, ellipses, sectors, text, images and clipping. Coordinates are in points (`uCsPaint`) |

Even in a program without a screen (the data layer), the print settings can be handled with the methods of the same names of `TCsSheetData`.

### 9.8 Print preview and PDF (a separate package)

**What it is for**: check the sheet as it will look when printed, and turn it into a PDF file as it is. It does not print on paper (a PDF can be printed from any PC). It is a package separate from the main body, so only the applications that need it include it.

**How to include it**: for a screen application, add **cxsheetprint** to the required packages and write `uses uCsPrintUI;` in some unit. That alone makes "Print Preview" appear in the right-click menu and in the "File" group of the button row (the button row reads the commands when it is made, so make sure `uCsPrintUI` is loaded before the components are made. Writing it in the uses of the form's unit is enough). A program without a screen can make a PDF with only **cxsheetprintcore**.

**The preview window**

- Buttons at the top: previous page, next page (also PageUp, PageDown), page number, zoom (fit to page, 50 to 200 %), print settings, save as PDF, close (also Esc).
- The **print settings** window has 4 tabs (Paper, Margins, Header/Footer, Sheet). With OK, the sheet's print settings (`PageSetup` of 9.7) change and the pages are laid out again. Changes to the paper, margins and so on are reverted by one "Undo" of the sheet. Changes to the print area and the repeated titles are held as definitions of names, so they are not a target of undo.
- Merge codes can be used in the header and footer: `&P` page number, `&N` number of pages, `&D` date, `&T` time, `&A` sheet name, `&F` file name, `&&` is `&` itself.

**The rules of layout** (the same way of thinking as Excel)

- If there is a print area, only that range. If not, from the places with values or formats, up to the bottom right of the images.
- Columns and rows are packed into the paper minus the margins and divided into pages. Manually inserted page breaks come first. The repeated title rows and columns are also put at the head from the 2nd page on. Hidden rows and columns are skipped.
- A scale (10 to 400 %), or "fit to N pages wide × M pages tall" (it looks for the scale that fits in steps of 1 %. 0 means that direction is not decided).
- The order of pages (down then right / right then down), and centering on the page (horizontal, vertical).
- The column widths and row heights use the same as the screen (the width at 100 % zoom). So **the page breaks you see in the preview and the page breaks of the PDF are always the same**. Only the wrapping inside cells may differ slightly because of the difference in character widths between the screen font and the PDF font.

**How cells are drawn**: fill, gridlines (when set to print), borders, text (alignment, indent, overflow, `#` for numbers that do not fit, wrapping, shrink to fit, merging, rich text, data bars), images, floating objects, row and column headings (when set to print), and the header and footer. The displayed text and colors are made by the same functions as the screen, so the display of numbers is the same as the screen. What is not drawn: rotation of text and vertical writing (drawn without rotation), icon sets, fill patterns (painted with the foreground color), and diagonal borders.

**The PDF font**

- The default is **BIZ UDGothic (OFL version)**, distributed together with the application. Put it at `fonts\BIZUDGothic-Regular.ttf` in the application's folder and attach the license text `OFL.txt`. You get a PDF that looks the same on both Windows and Linux.
- To use other fonts, write in **`CsPdfFonts.ini`** in the application's folder, in a section per OS, the font folder and "cell font name=file,number". The number is which one (from 0) within a .ttc (font collection). Write a bold file as "name:Bold". A font not in the table becomes the default font.

```ini
[Windows]
FontDir=C:\Windows\Fonts
Meiryo=meiryo.ttc,0
Meiryo:Bold=meiryob.ttc,0
```

- A .ttc is rebuilt into a temporary file only while the PDF is being written, and is deleted when writing is finished (so that Windows fonts are not distributed or left behind). Fonts in CFF form (such as Noto Sans CJK) cannot be used.
- When there is no bold file, the outline of the characters is also painted to look bold. Italic is drawn by slanting the characters.
- **4-byte characters** (such as "𠮷") cannot be handled by the PDF component (fcl-pdf), so they become "〓" in the PDF. When saved as PDF, the number of replaced characters is reported (the screen and the content of the cells keep the correct characters).

**What to use** (by category, in alphabetical order)

| Category | Name | Description |
|---|---|---|
| PDF | `CsPdfDefaultFont`, `CsPdfFontIni` | Variables for the location of the default font file and of the font table file. If empty, `fonts\BIZUDGothic-Regular.ttf` and `CsPdfFonts.ini` in the application's folder (`uCsPdf`) |
| PDF | `CsSavePdf(sheet, file)` | Makes one sheet into a PDF with its print settings. Returns the number of pages written. There is also a form that receives a report (`TCsPdfReport`: the number of pages, the number of characters turned into "〓"). If you pass a book, all the sheets are put in order into one PDF. If there is nothing to print, `ECsPrint` |
| PDF | `CsSavePdfLayouts(list of layouts, file)` | Makes layouts you built yourself into a PDF |
| PDF | `TCsPdfPainter` | The drawing target that draws to a PDF (a child of `TCsPainter` of 9.7). Used when you add pages and draw yourself |
| Screen | `CsSheetLayout(sheet)` | Makes a layout with the print settings and fonts of the sheet on screen (`uCsPrintUI`) |
| Screen | `CsShowPrintPreview(sheet, file name)` | Opens the preview window (waits until it is closed). The file name is used for `&F` and as the suggested name of the PDF (may be omitted) |
| Screen | `TCsPageSetupForm`, `TCsPrintPreviewForm` | The print settings window and the preview window. Used when opening from your own menu, and for tests |
| Layout | `TCsPrintLayout` | The layout (`uCsPrintLayout`). `Build` divides it into pages, and returns `PageCount`, `Pages` (the columns and rows of each page) and `ScalePct` (the scale) |
| Layout | `CsPaintPrintPage(drawing target, layout, page)` | Draws one page to the drawing target (`uCsPrintCells`). Coordinates are in points with the top left of the paper as 0 |

## 10. Using it in a program without a screen (the data layer)

### 10.1 What it is for

TCsheet holds the content of the table (cells, formats, formulas, undo records) in a part separate from the screen (the **data layer**). The TCsheet on screen only draws the data layer and passes operations to it.

If you use only the data layer, even a **program without a form** can build a table, calculate, and read and write files.

- Batch processing: every night, make a report in xlsx from the values in a database.
- Server: read a received xlsx, take out values and return them.
- Format conversion: xls to xlsx, CSV to an xlsx with formats.
- Tests: check the results of calculation without showing a screen.

| Screen component | Data layer | Role |
|---|---|---|
| TCsheetBook | **TCsWorkbook** | The book (the container of sheets. It holds one calculation mechanism) |
| TCsheet | **TCsSheetData** | One sheet |
| `Book.SaveToXlsx` and so on | `CsSaveXlsx(Book, …)` and so on | Reading and writing files (unit `uCsDataFile`) |

The units to use are **`uCsData`** (sheets and books) and **`uCsDataFile`** (files). Neither uses the LCL (screen components). The only package the project needs is LazUtils, and you add the location of the source to the unit search path. A working example is `demo\Lazarus\tcSheetHeadless\csheet_headless.lpr`.

### 10.2 Example

```pascal
program make_report;
uses SysUtils, uCsData, uCsDataFile;

var
  Book: TCsWorkbook;
  S: TCsSheetData;
  Pt: TCsStylePatch;
  Report: TCsXlsxReport;
  R: Integer;
begin
  Book := TCsWorkbook.Create;               // make a book (Free it at the end)
  try
    S := Book.NewSheet('Sales');             // make a sheet. The book owns the sheet (do not Free it)

    S.BeginOp;                               // write in bulk (works the same as BeginGroup in 4.4)
    try
      S.CellA1['A1'] := 'Price';
      S.CellA1['B1'] := 'Quantity';
      S.CellA1['C1'] := 'Amount';
      for R := 1 to 100 do
      begin
        S.Cell[0, R] := IntToStr(100 + R);
        S.Cell[1, R] := '3';
        S.Cell[2, R] := Format('=A%d*B%d', [R + 1, R + 1]);   // a formula
      end;
      S.CellA1['C102'] := '=SUM(C2:C101)';
    finally
      S.EndOp;                               // calculate only once here
    end;
    WriteLn('Total: ', S.CellText(2, 101));  // reading is the same as on screen

    Pt := CsPatch([spBold]);                 // a format (written the same as 5.3)
    Pt.Style.Bold := True;
    S.ApplyStyle(CsRange(0, 0, 2, 0), Pt);

    CsSaveXlsx(Book, 'report.xlsx');         // save to xlsx

    Report := CsLoadXlsx(Book, 'in.xlsx');   // reading: the sheets of the book are replaced with the content of the file
    try
      if Report.Count > 0 then WriteLn(Report.Text);   // what could not be held (the same as 7.3)
    finally
      Report.Free;
    end;
  finally
    Book.Free;
  end;
end.
```

### 10.3 Differences from the TCsheet on screen, and what is the same

- **What gives the same result**: how values are decided, formats, formulas, spilling, references to other sheets, insert and delete, sort, fill, merge, borders, hiding, undo. This is because the TCsheet on screen uses the same data layer inside.
- **The file formats are also the same.** A file saved in the data layer can be opened with `TCsheetBook.LoadFromXlsx` and so on on screen. The reverse also works.
- **Differences in names**: the enclosure for bulk writing is `BeginOp`–`EndOp` (`BeginGroup`–`EndGroup` on screen). The size of a sheet is `RowCount` and `ColCount` (`SheetRowCount` and `SheetColCount` on screen). The list is in R9.
- **Exceptions** are the same as on screen (D-7): a mistake in reading is `ECsFormat` (the book stays as it was), an invalid address is `ECsRef`.
- **The language of notices**: with or without a screen, `uCsLang` (cxsheetcore) decides the language once at startup from `Language` in `[CX]` of WebView2.ini (or the Windows display language if absent). For a language other than Japanese, the text is replaced by the `.po` built into the EXE (`source\lang\sheet.<language>.po`). A program without a screen works the same way. `CsLangCode` (`'ja'`, `'en'`) tells the current language.

### 10.4 Using the data layer from the TCsheet on screen

From the TCsheet on screen too, you can use the data layer directly with `Sheet.Data` (TCsSheetData). It does not go through the screen, so it is faster when writing a large number of cells. Between `Sheet.Data.BeginUpdate` and `EndUpdate`, redrawing is also done once at the end.

### 10.5 Handling a large number of rows without a screen

The data layer without a screen has a row limit of 1,048,576 rows by default (the same as Excel). If you call `CsSetRowLimit(CsNoRowLimit)`, the limit is removed (as far as memory allows). The limit of the TCsheet on screen does not change. **Do not call it in an application with a screen.**

There are 3 steps.

1. **Call `CsSetRowLimit(CsNoRowLimit)` once before making the book.** It affects the whole application.
2. **Decide the size of the sheet** (`ResizeSheet`). When a formula points to a lower row such as `A5000000`, you need the size up to that row.
3. **Choose the saving format by the row limit in 1.2.**

```pascal
program big_table;
{$mode objfpc}{$H+}
uses SysUtils, uCsfTypes, uCsData, uCsDataFile;

var
  Book: TCsWorkbook;
  S: TCsSheetData;
  Lost, N: Integer;
begin
  CsSetRowLimit(CsNoRowLimit);               // remove the row limit (once, before making the book)
  Book := TCsWorkbook.Create;
  try
    S := Book.NewSheet('Large');
    S.ResizeSheet(CsMaxRows, 26);            // the full size of the limit (unused rows do not use memory)
    Lost := CsLoadCsv(S, 'data.csv');         // read a CSV (the number of values that did not fit is returned)
    WriteLn('Values that did not fit: ', Lost);
    N := S.UsedRange.Row2;                    // the last row in use (counted from 0)
    S.ResizeSheet(N + 100, 26);

    WriteLn('Number found: ', S.CountMatches('Tx99999', [cfMatchCase]));
    WriteLn('Number replaced: ', S.ReplaceAll('Tx99999', 'Tz99999', [cfMatchCase]));
    S.SortRange(CsRange(0, 0, 9, N), 0, True, True);        // column A ascending (row 1 is a header)
    S.MoveRange(CsRange(9, 0, 9, N), 11, 0);                 // move column J to column L

    S.Cell[10, 1] := '=C2*D2';                // a formula
    CsSaveBookFile(Book, 'big.cxls');         // save with formulas and formats (.cxls)
    CsSaveCsv(S, 'big_values.csv', CsRange(0, 0, 11, N), ceUtf8);   // only the values to a CSV
  finally
    Book.Free;
  end;
end.
```

The names used are in R9.

**Notes on use**

- Stopping the undo records with `SetUndoLimit(0)` reduces both memory and time. Stop them when you rebuild a large table in one go.
- A reference to a whole column (`A:A`) points up to the new limit (2 billion rows), but the calculation counts only the cells with values, so the time is proportional to the number of items.

---

## 11. Making it a database front end

### 11.1 The idea

This is a way of using it where a database table is shown in TCsheet, and the user views and edits it with the same operations as Excel. To connect, use the component **TCsDBLink** ([cx/ext] in the palette. Unit `uCsDBLink`).

TCsDBLink connects the database table (Lazarus's `TDataSet`) and the sheet (TCsheet) with the following two. Since it is a `TDataSet`, any DataSet such as SQLdb (`TSQLQuery`), `TBufDataset` or `TDbf` can be used the same way.

| Procedure | What it does | When to call |
|---|---|---|
| **`Load`** (DataSet → sheet) | Shows all the rows of the DataSet on the sheet. Row 1 holds the column names | When the screen is opened, and for a "Reload" button |
| **`Apply`** (sheet → DataSet) | Writes the rows edited, added and deleted on the sheet to the DataSet. Only the fields with different values are written | A "Save" button, before closing the screen |

**Why it writes in bulk instead of writing every time a cell is edited**: in a spreadsheet, the user changes many cells at once by paste, fill, sort and undo. If you write to the database one by one, a failure in the middle leaves a state where only half was written. Writing in bulk at the end makes it easier to match a database transaction (write everything, or cancel everything). For when you want to write at once, there is also an immediate form (11.4).

**It is the application that sends to the database**: TCsDBLink writes only as far as the DataSet. Sending from the DataSet to the database (`ApplyUpdates`) and committing (`Commit`) are written by the application, because the way of sending differs by kind of DataSet.

### 11.2 The simplest way to use it

On a form, place the SQLdb components (`TSQLite3Connection` and so on, `TSQLTransaction`, `TSQLQuery`), a `TCsheetBook` and a `TCsDBLink`, and set the properties of TCsDBLink.

| Property | Value to set | Meaning |
|---|---|---|
| `DataSet` | `SQLQuery1` | The table to connect |
| `Sheet` | The sheet to show (in code, `Book.Sheets[0]` and so on) | The sheet is inside the TCsheetBook, so it is usually set in code |
| `KeyField` | `'id'` and so on | The field that tells rows apart (the primary key). If empty, the 1st field |

```pascal
uses DB, sqldb, uCsheet, uCsDBLink;

procedure TForm1.FormShow(Sender: TObject);
begin
  SQLQuery1.SQL.Text := 'select id, code, name, price from goods order by id';
  SQLQuery1.Open;
  CsDBLink1.Load;                              // DataSet → sheet
end;

procedure TForm1.BtnSaveClick(Sender: TObject);
begin
  CsDBLink1.Apply;                             // sheet → DataSet (edited, added and deleted rows)
  SQLQuery1.ApplyUpdates;                      // DataSet → database
  SQLTransaction1.CommitRetaining;             // commit
  ShowMessage(Format('Edited %d, added %d, deleted %d',
    [CsDBLink1.UpdatedCount, CsDBLink1.InsertedCount, CsDBLink1.DeletedCount]));
  BtnReloadClick(nil);                         // reload to show the IDs the database assigned
end;

procedure TForm1.BtnReloadClick(Sender: TObject);
begin
  SQLQuery1.Close;
  SQLQuery1.Open;
  CsDBLink1.Load;
end;
```

`Load` shows it as follows.

- **Row 1 holds the column names** (`DisplayLabel`), made bold and frozen. The columns are in the order of the visible fields of the DataSet. Fields of types that cannot be shown in a cell, such as BLOB, are not shown.
- **Values**: numbers as numbers, dates as dates (serial values; shown as `yyyy/m/d`), booleans as TRUE and FALSE, and null as an empty cell. Text fields that look like a number or a formula (`001`, `=x` and so on) are shown as text by putting `'` at the start (4.2).
- **Protecting the key** (`doLockKey`): the sheet is protected, and the header and the key cells of the rows read are locked (6.7). If the key were edited, you could no longer tell which row it was. The other cells and the empty rows below can be edited.
- **The undo records are cleared.** `Modified` (whether the sheet was changed) becomes `False`.

`Apply` scans the DataSet from the top only once and matches rows by key (it does not search with `Locate` row by row). So it does not easily become slow even with many rows (11.6).

### 11.3 Adding and deleting rows

- **Adding**: if you write in the empty rows below the rows read (`ExtraRows` rows; default 1000), `Apply` adds them to the DataSet. If the key cell is empty, the key assigned by the DataSet is written back to the sheet and locked. The automatic number of SQLdb (`autoincrement`) is not decided until it is sent to the database, so, as in the example of 11.2, reload after sending to show it.
- **Deleting**: if you delete a row on the sheet, `Apply` also deletes it from the DataSet (a row whose key existed at the time of reading and has disappeared from the sheet). To delete with a button, use `DeleteRows`, which deletes at once from both the sheet and the DataSet.

```pascal
procedure TForm1.BtnDeleteClick(Sender: TObject);
var
  Sel: TCsRange;
begin
  Sel := Book.ActiveSheet.Selection;
  if Sel.Row1 < 1 then Exit;                   // row 0 is the header
  CsDBLink1.DeleteRows(Sel.Row1, Sel.Row2);    // delete from both the sheet and the DataSet
  SQLQuery1.ApplyUpdates;
  SQLTransaction1.CommitRetaining;
end;
```

To not allow adding or deleting, remove `doAllowInsert` and `doAllowDelete` from `Options`.

### 11.4 Writing at once

If you set `WriteMode` to `dwImmediate`, every time the user confirms a cell (for paste and the like, once per operation), only the changed rows are written to the DataSet. `OnAfterApply` comes after writing, so send to the database there.

```pascal
procedure TForm1.ChkImmediateChange(Sender: TObject);
begin
  if CsDBLink1.Modified then BtnSaveClick(nil);  // before switching, write in bulk
  CsDBLink1.WriteMode := dwImmediate;
end;

procedure TForm1.CsDBLink1AfterApply(Sender: TObject);
begin
  if CsDBLink1.WriteMode = dwImmediate then
  begin
    SQLQuery1.ApplyUpdates;                    // each time it writes, send to the database and commit
    SQLTransaction1.CommitRetaining;
  end;
end;
```

The immediate form cannot be grouped in a transaction. If it fails in the middle, the rows up to that point stay written. Usually, use the bulk form (`dwOnApply`).

### 11.5 Values that cannot be written, and confirming before closing

When there is a row that cannot be written, such as when text is written to a numeric field, `Apply` raises the exception `ECsDBLink` and stops (also when the same key appears in 2 rows). To skip that row and continue without stopping, set `AAction` to `deSkip` in `OnApplyError`. The number of skipped rows is `SkippedCount`.

```pascal
procedure TForm1.CsDBLink1ApplyError(Sender: TObject; ARow: Integer; E: Exception; var AAction: TCsDBErrorAction);
begin
  AAction := deSkip;                           // skip that row and write the other rows
  ShowMessage(Format('Row %d could not be written: %s', [ARow + 1, E.Message]));
end;

procedure TForm1.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if CsDBLink1.Modified then
    case MessageDlg('Save the changes?', mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
      mrYes: BtnSaveClick(nil);
      mrCancel: CanClose := False;
    end;
end;
```

### 11.6 Large tables

- With 20,000 rows × 7 columns, `Load` takes about 1 second, and `Apply` with no changes about 0.1 second (reference values). For tables larger than that, narrow them down with the SQL `where` when reading.
- A value restored by undo or redo is also written by the next `Apply`.

### 11.7 The sample application

`demo\Lazarus\tcSheetDB` is an application that edits an SQLite database (`goods.db` next to the application. If it does not exist, it is made and sample rows are put in) with TCsheet. Reload, save, delete rows and write at once are included as in 11.2 to 11.5. On Windows it uses `sqlite3.dll` (if it is missing, for 64-bit, the `winsqlite3.dll` that comes with Windows), and on Linux `libsqlite3`.

The list of properties, methods and events is in R10.

### 11.8 Connecting in code without the component

When you want to decide how to show and write the columns yourself, you can connect with short code without using TCsDBLink. This is an example with column A (the 1st field) as the key. It does not add or delete (only edits).

```pascal
uses DB, uCsheet;

{ Show all the rows of the DataSet on the sheet. Row 1 holds the column names }
procedure DataSetToSheet(DS: TDataSet; Sheet: TCsheet);
var
  C, R: Integer;
begin
  Sheet.BeginImport;                          // an import does not keep undo records (4.4)
  try
    Sheet.ClearAll(CsRange(0, 0, Sheet.SheetColCount - 1, Sheet.SheetRowCount - 1));
    Sheet.SheetColCount := DS.FieldCount;
    for C := 0 to DS.FieldCount - 1 do
      Sheet.Cell[C, 0] := DS.Fields[C].DisplayLabel;
    R := 1;
    DS.First;
    while not DS.EOF do
    begin
      if R >= Sheet.SheetRowCount then Sheet.SheetRowCount := R + 1000;
      for C := 0 to DS.FieldCount - 1 do
        if not DS.Fields[C].IsNull then
          Sheet.Cell[C, R] := DS.Fields[C].AsString;
      Inc(R);
      DS.Next;
    end;
  finally
    Sheet.EndImport;
  end;
  Sheet.FrozenRows := 1;                      // freeze the header row
  Sheet.SetCellsLocked(CsRange(0, 0, DS.FieldCount - 1, 0), True);  // do not let the header row
  Sheet.SetCellsLocked(CsRange(0, 1, 0, R - 1), True);              // and the key column (column A) be edited
  Sheet.SetCellsLocked(CsRange(1, 1, DS.FieldCount - 1, R - 1), False);
  Sheet.ProtectSheet;
  Sheet.Modified := False;
end;

{ Write the values edited on the sheet back to the DataSet. Find rows by the key in column A, and write only the values that differ.
  Returns the number of rows written }
function SheetToDataSet(Sheet: TCsheet; DS: TDataSet): Integer;
var
  C, R: Integer;
  F: TField;
begin
  Result := 0;
  for R := 1 to Sheet.UsedRange.Row2 do
  begin
    if Sheet.Cell[0, R] = '' then Continue;
    if not DS.Locate(DS.Fields[0].FieldName, Sheet.Cell[0, R], []) then Continue;
    for C := 1 to DS.FieldCount - 1 do
    begin
      F := DS.Fields[C];
      if F.AsString <> Sheet.Cell[C, R] then
      begin
        if not (DS.State in [dsEdit]) then DS.Edit;
        if Sheet.Cell[C, R] = '' then F.Clear
        else F.AsString := Sheet.Cell[C, R];
      end;
    end;
    if DS.State = dsEdit then
    begin
      DS.Post;
      Inc(Result);
    end;
  end;
  Sheet.Modified := False;
end;
```

---

# Part 3 Features (comparison with others)

## 12. Features

The comparison with other products is gathered in a separate document, the **specification `TCsheet_Spec.md`**.

| What you want to know | Chapter of the specification |
|---|---|
| What it was compared with, and why those products | 1 |
| Number of functions and features (with FPSpreadsheet and Excel) | 2 |
| Speed (the conditions measured, test data, measured values) | 3 |
| Scrolling speed (redrawing of the screen) | 3.6 |
| What each file format can and cannot hold | 4 |
| Differences from Excel (comparison table of functions, differences in how formulas are written) | 5 |

---

# Part 4 Reference (for looking things up)

Part 4 is a list for looking up the meaning from a name. For the flow of use, read Part 2.

- Every table is divided **by category**, and within a category is in **alphabetical order**.
- "Column" and "row" are numbers counted from 0 (D-1). "Range" is a `TCsRange` (D-2).
- A mark such as "→ 4.4" is the section of Part 2 that has the explanation.

## R1. Types

The kinds of values (types) used in code. All of them can be used with `uses uCsheet` (`uCsData` without a screen).

**Cells and ranges**

| Type | Meaning | Values / content |
|---|---|---|
| `TCsKind` | The kind of a cell value (→ D-4) | `ckBool` (boolean), `ckEmpty` (empty), `ckError` (error value), `ckFormula` (formula), `ckNumber` (number; dates and times too), `ckText` (text) |
| `TCsRange` | A range of cells (→ D-2) | `Col1`, `Row1` (top left), `Col2`, `Row2` (bottom right). Both ends included. Made with `CsRange(col1, row1, col2, row2)` or `Sheet.RangeOf('A1:D3')` |
| `TCsShift` | In insert and delete, which way to shift the surrounding cells (→ 6.1) | `shDown` (down), `shEntireCol` (whole column), `shEntireRow` (whole row), `shRight` (right) |

**Formats**

| Type | Meaning | Values / content |
|---|---|---|
| `TCsBorderPreset` | How to draw borders (→ 5.2) | `bpAll` (grid), `bpBottom` (bottom), `bpLeft` (left), `bpNone` (none), `bpOutline` (outer frame), `bpRight` (right), `bpTop` (top) |
| `TCsHAlign` | Horizontal alignment | `haCenter` (center), `haCenterContinuous` (center across the selected range), `haDistributed` (distributed), `haFill` (repeat to fill), `haGeneral` (general: text left, numbers right), `haJustify` (justify), `haLeft` (left), `haRight` (right) |
| `TCsLineStyle` | The type of border line | `lsNone` (none), `lsThin` (thin), `lsMedium` (medium), `lsThick` (thick), `lsDouble` (double), `lsHair` (hairline), `lsDashed` (dashed), `lsDotted` (dotted), `lsDashDot`, `lsDashDotDot`, `lsMediumDashed`, `lsMediumDashDot`, `lsMediumDashDotDot`, `lsSlantDashDot` (dash-dot lines and so on) |
| `TCsNumCategory` | The category of number format (→ 5.2, R6) | `ncAccounting` (accounting), `ncCurrency` (currency), `ncCustom` (custom), `ncDate` (date), `ncGeneral` (general), `ncNumber` (number), `ncPercent` (percent), `ncText` (text), `ncTime` (time) |
| `TCsStyle` | All of the format of one cell (→ 5.3) | Font: `FontName`, `FontSize` (points; 0 is the Font of the sheet), `Bold`, `Italic`, `Strike`, `Underline`, `FontColor` (`clDefault` is the color of the sheet's Font). Fill: `FillColor` (`clNone` for none). Alignment: `HAlign`, `VAlign`, `Wrap` (wrapping), `Indent`, `ShrinkToFit` (shrink). Number format: `NumCategory`, `NumFormat`. Borders: `Borders[0..3]` (left, top, right, bottom; each with `Style` and `Color`), `Diagonal` and others |
| `TCsStylePatch` | "Only the items to change" of a format (→ 5.3) | `Fields` (the set of items to change) and `Style` (their values). Made with `CsPatch([spBold, …])`. Items: `spBold`, `spBorderBottom`, `spBorderLeft`, `spBorderRight`, `spBorderTop`, `spFill`, `spFontColor`, `spFontName`, `spFontSize`, `spHAlign`, `spIndent`, `spItalic`, `spNumber`, `spShrink`, `spStrike`, `spUnderline`, `spVAlign`, `spWrap` and others |
| `TCsUnderline` | The kind of underline | `ulDouble` (double), `ulDoubleAccounting` (double for accounting), `ulNone` (none), `ulSingle` (single), `ulSingleAccounting` (single for accounting) |
| `TCsVAlign` | Vertical alignment | `vaBottom` (bottom), `vaDistributed` (distributed), `vaJustify` (justify), `vaMiddle` (middle), `vaTop` (top) |

**Conditional formatting** (→ 5.6)

| Type | Meaning | Values / content |
|---|---|---|
| `TCsCondKind` | The kind of rule | `cfAverage` (above or below average), `cfBlanks` / `cfNoBlanks` (blank, not blank), `cfCellIs` (compare the cell value), `cfColorScale` (color scale), `cfDataBar` (data bar), `cfDuplicate` / `cfUnique` (duplicate, unique), `cfErrors` / `cfNoErrors` (error, not error), `cfExpression` (the formula is true), `cfIconSet` (icons), `cfText` (contains text and so on), `cfTop10` (top, bottom) |
| `TCsCondOp` | How to compare (`cfCellIs`, `cfText`) | `coBeginsWith` (begins with), `coBetween` / `coNotBetween` (between, outside), `coContains` / `coNotContains` (contains, does not contain), `coEndsWith` (ends with), `coEqual` / `coNotEqual` (equal, not equal), `coGreater` / `coGreaterEqual` (greater than, at least), `coLess` / `coLessEqual` (less than, at most) |
| `TCsCondRule` | One rule | Made with `CsCondRule(kind, range)`, and you set `Op`, `F1`, `F2` (the value or formula to compare; no `=`; addresses relative to the top left of the range), `Format` (the format when matched; a `TCsStylePatch`), `StopIfTrue` and so on |

**Operation settings**

| Type | Meaning | Values / content |
|---|---|---|
| `TCsAutoFillMode` | The kind of fill (→ 6.3) | `afAuto` (the same as the fill handle), `afCopy` (copy), `afFormats` (formats only), `afNoFormats` (without formats), `afSeries` (series) |
| `TCsEncoding` | The character code of CSV (→ 7.2) | `ceAuto` (reading: automatic detection; writing: UTF-8 with BOM), `ceCp932` (Shift_JIS), `ceUtf8`, `ceUtf8Bom` |
| `TCsEnterMoves` | Where to move after confirming with Enter | `emDown` (down), `emNone` (do not move), `emRight` (right) |
| `TCsFindOption` (the set is `TCsFindOptions`) | Search options (→ 6.4) | `cfInDisplay` (search the displayed text), `cfMatchCase` (distinguish case), `cfRegExp` (regular expression), `cfSelectionOnly` (only the selected range), `cfWholeCell` (the whole cell is the same) |
| `TCsImeMode` | The IME when typing | `imClose` (turn off), `imDontCare` (leave as the application's setting), `imOpen` (turn on Japanese input) |
| `TCsPasteMode` | The kind of paste (→ 6.3) | `pmAll` (all), `pmFormats` (formats only), `pmValues` (values only) |
| `TCsSeriesOptions` | The settings for creating a series (→ 6.3) | `ByRows` (is it in the row direction), `DateUnit` (`duDay` day, `duMonth` month, `duWeekday` weekday, `duYear` year), `HasStop` and `StopValue` (stop value), `SeriesType` (`stAutoFill`, `stDate` date, `stGrowth` multiply, `stLinear` add), `Step` (increment), `Trend` (trend) |
| `TCsSortOptions` / `TCsSortSpec` | The settings for sorting (→ 6.2) | Made with `CsSortOptions(list of keys, has header, distinguish case, sort columns)`. A key is `CsSortSpec(column, ascending)` |

**Others**

| Type | Meaning | Values / content |
|---|---|---|
| `TCsCommand` | The number of a command (the operation of a button or menu) (→ 9.5, R5) | `cmBold` and so on |
| `TCsImage` | One image (→ 6.6) | `Data` (the content of the file), `Ext` (`png`, `jpeg`, `gif`, `bmp`), `Name`, `Col`, `Row` (the cell it is anchored to), `DX`, `DY` (the offset from the top left of the cell), `Width`, `Height` |
| `TCsRichRun` (the sequence is `TCsRichRuns`) | The format of part of the characters in rich text (→ 6.6) | `Start`, `Len` (from which character and how many; from 0), `Bold`, `Italic`, `Color`, `FontName`, `FontSize` and others. Made with `CsRichFontRun(…)` |
| `TCsSheetVisibility` | The visibility of a sheet (→ 6.7) | `svHidden` (hidden), `svVeryHidden` (does not appear even in the list for unhiding), `svVisible` (visible) |
| `TCsXlsxReport` | The report of what could not be held in reading and writing (→ 7.3) | `Count` (the number of items), `Text` (the text of the list), `SheetName[i]`, `ItemName[i]`, `ItemCount[i]`. The receiver does `Free` |
| Exceptions `ECsFormat`, `ECsRef`, `ECsSort` | Notices of mistakes (→ D-7) | `ECsFormat`: the format of the file being read is invalid. `ECsRef`: an address, range or name is invalid. `ECsSort`: it cannot be sorted (it contains merged cells, and so on) |

## R2. TCsheet (the component for one sheet)

**TCsheet** is a component that shows one table and receives operations (unit `uCsheet`. The base class is Lazarus's `TCustomGrid`). The sheets inside a TCsheetBook are also each a TCsheet (you get them with `Book.ActiveSheet` and so on → 4.1).

### R2-1. Properties

**Cells and state**

| Name | Type | Meaning |
|---|---|---|
| `ActiveCol` / `ActiveRow` | Integer | The column and row of the active cell (the cell with the thick frame). Read-only |
| `CanUndo` / `CanRedo` | Boolean | Whether there is an operation that can be undone or redone. Read-only |
| `Cell[column, row]` | string | Read and write the typed text of a cell (→ 4.2). It is the default property, so it can also be written `Sheet[0, 0]` |
| `CellA1['B5']` | string | The same as `Cell`. The address is written in A1 form |
| `CellCount` | Integer | The number of cells in use. Read-only |
| `Data` | TCsSheetData | The data layer inside (→ 10.4) |
| `Editing` | Boolean | Whether input is in progress now. Read-only |
| `Engine` | TCsfEngine | The calculation mechanism (→ 8.10). The sheets in a book share one |
| `LastChangedRange` | TCsRange | The range enclosing the cells whose value or format changed in the latest operation (→ 9.4). Read-only |
| `Modified` | Boolean | Whether it was changed after saving or reading (→ 7.2). Read and write |
| `Selection` | TCsRange | The selected range. Read and write |
| `SheetName` | string | The name of the sheet (to change it, use `Book.RenameSheet`) |
| `UsedRange` | TCsRange | The range in use (→ 4.5). Read-only |

**Size and look of the sheet**

| Name | Type | Default | Meaning |
|---|---|---|---|
| `AutoFitMaxWidth` | Integer | 400 | The upper limit of automatic column width adjustment (px) |
| `ColWidths[column]` / `RowHeights[row]` | Integer | | Column width and row height (px; before zoom. 0 for hidden) |
| `DefaultColWidth` / `DefaultRowHeight` | Integer | 64 / 20 | The default column width and row height (px) |
| `FrozenCols` / `FrozenRows` | Integer | 0 | The number of left columns and top rows that do not move when scrolling (→ 5.4) |
| `GridLineColor` | TColor | $E0E0E0 | The color of the gridlines |
| `SheetColCount` / `SheetRowCount` | Integer | 26 / 1000 | The number of columns (1 to 16,384) and rows (1 to 1,048,576) (→ 4.5). Changing it clears the undo records |
| `ShowGridLines` | Boolean | True | Show gridlines |
| `ShowHeaders` | Boolean | True | Show the column headers (A, B…) and the row numbers |
| `ZoomPercent` | Integer | 100 | The zoom (10 to 400). In a book, the same for all the sheets |

**Operation settings**

| Name | Type | Default | Meaning |
|---|---|---|---|
| `CalcMode` | TCsfCalcMode | cmAuto | Automatic calculation (`cmAuto`) or manual (`cmManual`) (→ 8.8). The names of the values are in the unit `uCsfEngine` |
| `CellMenu` / `HeaderMenu` | Boolean | True | Show a menu on right-click of a cell or a header (→ 9.2) |
| `DynamicArrays` | Boolean | True | Calculate a range in a formula as an array as it is, and spread the result (→ 8.6). False: a range becomes one value on the same row or column as the formula cell (the behavior of old Excel). Affects the whole book |
| `EnterMoves` | TCsEnterMoves | emDown | Where to move after confirming with Enter |
| `FillHandle` | Boolean | True | Show the fill handle (drag it for a series) at the bottom right of the selected range |
| `FormulasEnabled` | Boolean | True | If False, formulas are not calculated (only the text of the formula is kept) |
| `ImeMode` | TCsImeMode | imDontCare | The state of the IME when typing |
| `MiniBar` | Boolean | True | Show a small row of format buttons on right-click |
| `ReadOnly` | Boolean | False | Do not let screen operations change it (→ 6.8). It can be written from code |
| `UndoLimit` | Integer | 100 | The number of operations that can be undone (0 does not record) |

In addition, the properties common to Lazarus components can be used (R2-4).

### R2-2. Methods

**Reading and writing cells** (→ Chapter 4)

| Name | Meaning |
|---|---|
| `CellKind(column, row): TCsKind` | The kind of the typed value (a formula is `ckFormula`) |
| `CellNum(column, row): Double` | The value as a number (for a formula, the number of the result. 0 if not a number) |
| `CellResultKind(column, row): TCsKind` | The kind of the result of a formula |
| `CellText(column, row): string` | The displayed text (with the format applied. For a formula, the result) |
| `ColIndex('AA'): Integer` / `ColName(column): string` | Conversion between the letters and the number of a column (`AA` → 26, 0 → `A`) |
| `RangeOf('B5:D9'): TCsRange` | Make a range from address text (`'A:A'`, `'3:5'` too). `ECsRef` if invalid |
| `SetCell(column, row, text)` | Write, treated the same as typing on screen (events occur. → 4.2) |
| `SetFormulaResult(column, row, kind, number, text)` | Put in the result of a formula cell from outside (it returns to the calculated result at the next calculation) |

**Bulk writing and undo** (→ 4.4, 6.5)

| Name | Meaning |
|---|---|
| `BeginGroup` / `EndGroup` | Make the changes in between one undoable operation. Calculation and notification are also once at the end |
| `BeginImport` / `EndImport` | Importing a large amount. Does not keep undo records (the records so far are cleared when it starts) |
| `BeginUpdate` / `EndUpdate` | Stop only the redrawing of the screen |
| `ClearUndo` | Clear the undo records |
| `Undo` / `Redo` | Undo and redo |

**Calculation** (→ Chapter 8)

| Name | Meaning |
|---|---|
| `Calculate` | In manual calculation, calculate the formulas waiting for calculation |
| `CalculateFull` | Recalculate all the formulas |
| `CellFormulaOk(column, row): Boolean` | Whether the formula is in a form that can be calculated (False for a mistake in how it is written) |
| `DefineName(name, definition[, sheet number])` | Define a name (→ 8.7). There are also `DeleteName`, `RenameName`, `NameText`, `NameCount`, `NameAt` and `NameRange` |
| `SpillAnchor(col, row, out col, out row)` / `SpillRange(col, row, out range)` | For a cell of spilled values, the original formula cell and the spilled range (→ 8.6) |
| `VerifyFormulas: Integer` | For checking: recalculate all the formulas and return the number of cells whose result changed (0 means correct) |

**Formats** (→ Chapter 5)

| Name | Meaning |
|---|---|
| `ApplyStyle(range, patch)` | Change format items together (→ 5.3) |
| `AutoFitCol(column)` / `AutoFitRow(row)` | Decide the column width or row height to fit the content |
| `ClearAll` / `ClearContents` / `ClearFormats(range)` | Clear everything, only the content, only the formats (→ 5.5) |
| `HideCols` / `HideRows` / `ShowCols` / `ShowRows(range)` | Hide and show columns and rows |
| `IsColHidden(column)` / `IsRowHidden(row)` | Whether it is hidden |
| `IsMerged(col, row)` / `MergeAt(col, row)` / `MergedArea(i)` / `MergedCount` | Information on merging |
| `MergeCells(range)` / `UnmergeCells(range)` | Merge, unmerge |
| `SetBorderPreset(range, how to draw, line, color)` | Borders |
| `SetFill(range, color)` | Fill (`clNone` for none) |
| `SetFont(range, name, size, style, color)` | Font (the style is `[fsBold, fsItalic, fsUnderline, fsStrikeOut]`) |
| `SetNumberFormat(range, category, format code)` | Number format (→ R6) |
| `StyleAt(col, row): TCsStyle` | The current format of that cell |

**Conditional formatting** (→ 5.6)

| Name | Meaning |
|---|---|
| `AddCondRule(rule)` | Add a rule (it gets the highest priority) |
| `ClearCondRules(range)` | Delete the rules that overlap the range |
| `CondRule(number)` / `CondRuleCount` | Read a rule, and the count (number 0 has the highest priority) |
| `CondStyleAt(col, row): TCsStyle` | The format used when drawing (the cell's format overlaid with the format of the matching rules) |
| `CondVisualAt(col, row, out look): Boolean` | The look of data bars and icons |
| `DeleteCondRule(number)` | Delete a rule |

**Operations on ranges** (→ Chapter 6)

| Name | Meaning |
|---|---|
| `AutoFill(source range, target range[, kind]): Boolean` | The same as dragging the fill handle (→ 6.3) |
| `ClipboardIsSheet: Boolean` | Whether the clipboard content is a copy from TCsheet |
| `Copy` / `Cut` / `Paste([kind])` | Copy, cut, paste (uses the clipboard) |
| `CountMatches(text, options): Int64` | The number of matching cells |
| `DeleteCells(range, how to shift): Boolean` / `InsertCells(range, how to shift): Boolean` | Delete and insert (False when impossible, changing nothing) |
| `EnsureVisible(col, row)` | Scroll until that cell is visible |
| `FillDown(range)` / `FillRight(range)` | Copy the first row (column) down (right) |
| `FillSeries(range, settings): Boolean` / `SeriesDefaults(range)` | Create a series (Excel's "Fill → Series") |
| `Find(text, options, position): Boolean` / `FindNext(text, options)` / `FindPrev` | Search (when found, that cell is selected) |
| `GuessSortHeader(range, isColumn): Boolean` | Whether the first row of the range looks like a header |
| `ReplaceAll(search, replacement, options): Int64` | Replace all, and return the number replaced |
| `SelectA1('B2:D5')` / `SelectRange(range)` | Select a range |
| `SelectionStats(out count, out sum): Boolean` | The count and the sum of the number cells in the selected range |
| `Sort(range, key column, ascending, has header)` / `SortEx(range, settings)` | Sort (→ 6.2) |

**Comments, links, rich text, images** (→ 6.6)

| Name | Meaning |
|---|---|
| `AddImage(image)` / `AddImageFile(file, col, row): Integer` | Add an image (returns its number) |
| `ClearComments(range)` / `CommentAt(col, row)` / `CommentCount` / `SetComment(col, row, text)` | Comments (Excel's notes). `SetComment` with '' deletes |
| `ClearHyperlinks(range)` / `HyperlinkAt(col, row)` / `HyperlinkCount` / `SetHyperlink(col, row, target)` | Hyperlinks. The target is a URL, a file, or `#Sheet2!B3` (inside the book) |
| `CopyImage(cut)` / `PasteImage` / `ClipboardHasImage` | Put the selected image on the clipboard (`True` means cut), paste the image on the clipboard, and whether there is an image (`False` if text or a cell range is there together) |
| `DeleteImage(number)` / `Image(number)` / `ImageCount` / `ImageAt(X, Y)` / `ImageRect(number)` / `SetImage(number, image)` | Reading and writing images |
| `FollowHyperlink(col, row)` / `HyperlinkTarget(col, row)` | Open a link, and where it opens (a `=HYPERLINK(…)` formula too) |
| `RichAt(col, row)` / `SetRichText(col, row, text, runs)` | Rich text (formats for only part of the characters) |

**Protection** (→ 6.7)

| Name | Meaning |
|---|---|
| `CanEdit(col, row): Boolean` | Whether that cell can be changed under protection |
| `CellLocked(col, row)` / `RangeLocked(range)` / `SetCellsLocked(range, locked)` | The lock of cells (the mark of cells that cannot be changed when protected) |
| `ProtectSheet([password, what to allow]): Boolean` / `UnprotectSheet([password]): Boolean` | Protect and unprotect the sheet. Read the state with `SheetProtected` and `ProtectAllow` |

**Input and commands**

| Name | Meaning |
|---|---|
| `BeginEdit` / `CancelEdit` / `CommitEdit: Boolean` | Start, cancel and confirm input |
| `CommandChecked(command)` / `CommandEnabled(command)` / `Execute(command)` | Read the state of a command, and call it (→ 9.5, R5) |
| `InputControl: TCsInput` | The component that receives input (the focus is always here. Use it for `ActiveControl`) |

**Files** (one sheet. For the whole book, see R3. → Chapter 7)

| Name | Meaning |
|---|---|
| `LoadFromCsv(file[, col, row, character code]): Integer` | Read a CSV. Returns the number dropped because it did not fit |
| `LoadFromFile` / `LoadFromStream` / `SaveToFile` / `SaveToStream` | The own format (as a book of one sheet). `LoadFromFile` and `SaveToFile` are decided by the extension: only `.cxls` and `.csv` (others are `ECsFormat`) |
| `SaveToCsv(file[, range][, character code])` | Write to a CSV (as the typed text) |

### R2-3. Events

How to use events is in 9.4.

| Name | When it occurs |
|---|---|
| `OnBeforeCellChange(Sender, col, row, new text, var Allow)` | Before a cell changes by input, paste, clear and so on. `Allow := False` does not change it (→ 6.8) |
| `OnBeforePaste(Sender, var Allow)` / `OnPasted(Sender, count, skipped count)` | Before and after a paste |
| `OnBeginEdit(Sender, col, row, var Allow)` / `OnEndEdit(Sender, col, row, confirmed)` | The start of input (`Allow := False` does not start it) and the end |
| `OnCellChange(Sender, col, row)` | The content of a cell changed (input on screen, `SetCell`. Does not occur with `Cell[]`) |
| `OnCellMenuPopup(Sender, menu)` / `OnHeaderMenuPopup(Sender, menu, isColumn)` | Just before the right-click menu appears (→ 9.2) |
| `OnChanged(Sender)` | One undoable operation finished, was undone, or was redone |
| `OnCircularReference` | A circular reference was found (→ 8.8) |
| `OnFindRequest(Sender, isReplace)` | Ctrl+F, Ctrl+H (when only a TCsheet is placed. The application shows the find window) |
| `OnFormulaError` | An attempt was made, with `SetCell` or on screen, to put in a formula with a mistake in how it is written (→ 8.9) |
| `OnHyperlinkClick(Sender, target, var Handled)` | A link was clicked (→ 9.6) |
| `OnInputChange(Sender, text)` | The text being typed changed |
| `OnModified(Sender)` | `Modified` changed |
| `OnRangeChange(Sender, range)` | After paste, clear, sort, insert, delete |
| `OnSelectionChange(Sender)` | The active cell or the selected range changed |
| `OnStyleChange(Sender, range)` | After a format was changed |
| `OnZoomChange(Sender)` | The zoom changed |

### R2-4. Standard properties and events that can be used (inherited from Lazarus components)

The following can be used with the same meaning and the same behavior as in other Lazarus components.

| Category | Name |
|---|---|
| Placement | `Align`, `Anchors`, `BorderSpacing`, `Constraints`, `Visible`, `Enabled` |
| Look | `Color`, `Font` (`ParentFont`), `BorderStyle`, `ScrollBars`, `PopupMenu`, `ShowHint` (`ParentShowHint`) |
| Focus | `TabOrder`, `TabStop`, `OnEnter`, `OnExit`, `OnClick` |

`DefaultColWidth` and `DefaultRowHeight` are the default column width and row height of the sheet (R2-1). The number of rows and columns of the sheet is decided with `SheetColCount` and `SheetRowCount`, not `ColCount` and `RowCount`.

### R2-5. Methods used by components and extensions

They are not used in ordinary applications. They are used when components such as the button row (R4) and the printing extension (9.7, 9.8) operate TCsheet.

| Name | Meaning |
|---|---|
| `ExportJson(stream)`, `ImportJson(stream)` | Write and read this one sheet as JSON (used by TCsheetBook) |
| `SheetIdOf` | The number of the sheet (within the TCsheetBook) |
| `StateText`, `InputText`, `InputHandle`, `InputKey` | The text and state of input in progress, used by the status bar and formula bar |
| `EditRichSync`, `EditRichToggle` | Operations on rich text during input (formats for each character within a cell) |
| `StyleIdAt`, `StyleCount`, `DefaultFontPoints` | The number and count of formats, and the default character size (points) |
| `BeginFormatPainter`, `FormatPainterActive` | The start of format copying (the brush) and its current state |
| `HideMiniBar` | Hide the mini toolbar |
| `BuildCellMenu`, `BuildHeaderMenu`, `ContextMenuFor` | Build the right-click menu (cell, header) |
| `ApplyTableStyle`, `TableRangeAt` | Apply a table style, and the range of the table that a cell is in |
| `GetSelImage`, `SetSelImage`, `ImgRectFrom`, `ImgPic`, `ImgCacheClear`, `ImgEditable`, `ImgDragRect`, `ImgDrop`, `ImgKey` | Taking out and replacing images, position, mouse and key operations |
| `AddSheetCmdItems`, `SheetCmdClick` | Show commands added by an extension in the menu, and run them |
| `GetPageSetup`, `SetPageSetup` | The print settings (reading and writing `PageSetup`) |
| `PaintSheet`, `PaintedCells`, `DrawText`, `DrawColor`, `LeftCol` | Drawing, and the position on screen (used by tests and printing) |

## R3. TCsheetBook (the component that holds sheets)

**TCsheetBook** is a component that holds several sheets (TCsheet) switched with tabs (the base class is `TCustomPanel`). It can hold the button row, formula bar, sheet tabs and status bar inside (→ 3.1). Reading and writing files is for the whole book, so it is here.

**Sheets** (→ 4.1, 4.6)

| Name | Meaning |
|---|---|
| `ActiveIndex` / `ActiveSheet` | The number of the current sheet, and the sheet (changing the number switches) |
| `AddSheet(name): TCsheet` | Add a sheet. If the name is empty, `SheetN`; if the same name exists, ` (2)` is added. A name that breaks the rules gives `ECsRef` |
| `ByName(name): TCsheet` / `IndexOfName(name): Integer` | Look up by name (nil, −1 if none) |
| `DeleteSheet(number): Boolean` | Delete (the last sheet cannot be deleted; False) |
| `HideSheet(number[, very])` / `UnhideSheet(number)` / `UnhideSheetAsk` / `SheetVisibility(number)` / `VisibleSheetCount` | Hide and show sheets again (→ 6.7). At least one visible sheet always remains |
| `MoveSheet(from, to)` / `RenameSheet(number, name): Boolean` | Change the order, rename |
| `SheetCount` / `Sheets[number]` | The number of sheets, the sheet |

**Look**

| Name | Default | Meaning |
|---|---|---|
| `ShowFormulaBar` / `ShowStatusBar` / `ShowTabs` / `ShowToolbar` | True | Show or hide the components inside |
| `UseBuiltIn` | True | Hold the components inside. False means not (when placing the components separately. → 3.2) |
| `ZoomPercent` | 100 | The zoom of all the sheets |

**Components inside** (nil when `UseBuiltIn` is False)

| Name | Meaning |
|---|---|
| `FormulaBar` / `SheetTabs` / `StatusBar` / `Toolbar` | The formula bar, sheet tabs, status bar and button row (→ R4) |

**Files** (→ Chapter 7. `Report` is the report of what could not be held, and the receiver does `Free`)

| Name | Meaning |
|---|---|
| `LoadFromFile` / `LoadFromStream` / `SaveToFile` / `SaveToStream(stream)`, `LoadFromFile(file[, out Report])` / `SaveToFile(file[, out Report])` | A file decides the format by its extension (.cxls, .xlsx, .xls, .ods for all the sheets; .csv, .html, .md, .wiki for the current sheet only. When reading, html, md and wiki make a sheet per table). An unknown extension or unreadable content gives `ECsFormat`. A stream is always in the .cxls form. `Report` holds what was dropped or could not be written (`nil` if none. The caller frees it) |
| `LoadFromHtml(file[, out Report])` / `SaveToHtml(file[, out Report])` | HTML (reading: a sheet per `<table>`. Writing: only the current sheet) |
| `LoadFromMarkdown(file[, out Report])` / `SaveToMarkdown(file[, out Report])` | A Markdown table (reading: a sheet per table. Writing: the current sheet. Formulas become values) |
| `LoadFromOds(file[, out Report])` / `SaveToOds(file)` | ods (LibreOffice) |
| `LoadFromWiki(file[, out Report])` / `SaveToWiki(file[, out Report])` | A Wiki table (MediaWiki). Used the same as Markdown |
| `LoadFromXls(file[, out Report])` / `SaveToXls(file[, out Report])` | xls (Excel 97–2003) |
| `LoadFromXlsx(file[, out Report])` / `SaveToXlsx(file)` | xlsx (Excel) |

**Defined names, search, protection**

| Name | Meaning |
|---|---|
| `DefineName(name, definition[, sheet number])` / `DeleteName` / `NameAt` / `NameCount` / `NameText(name)` / `RenameName(old, new)` | Defined names (→ 8.7). If the sheet number is omitted, for the whole book |
| `FindNextWrap(text, options): Boolean` | Search. When it reaches the end, it goes once more from the head |
| `ProtectBook([password])` / `ProtectBookAsk` / `UnprotectBook([password])` / `BookProtected` | Book protection (stops adding, deleting, renaming sheets and so on) |
| `ShowFindDialog(isReplace)` | Show the find and replace window (the same as Ctrl+F, Ctrl+H) |

**Events** (→ 9.4)

| Name | When it occurs |
|---|---|
| `OnActiveSheetChange` | The current sheet changed |
| `OnCellsChanged(Sender, sheet)` | Cells of some sheet changed |
| `OnConfirmDelete` | Confirmation before deleting a sheet that has content |
| `OnEditBegin` / `OnEditEnd(Sender, sheet)` | Input started or ended on some sheet |
| `OnRangeChanged(Sender, sheet, range)` | On some sheet, values or formats changed by one operation. The range encloses the changed cells (→ 9.4) |
| `OnSelectionChange(Sender, sheet)` | The selection changed on some sheet |
| `OnSheetAdded` / `OnSheetDeleted` / `OnSheetRenamed(Sender, number)` | A sheet was added, deleted or renamed |

**Standard properties and events that can be used**: `Align`, `Anchors`, `BorderSpacing`, `Constraints`, `Color`, `Font` (`ParentFont`), `TabOrder`, `TabStop`, `Visible`, `Enabled` and `PopupMenu` can be used with the same meaning and the same behavior as in other Lazarus components.

**Methods used by components** (not used in ordinary applications. They are used when components such as the button row (R4) operate TCsheetBook): `RegisterPart`, `UnregisterPart` (connect and disconnect components), `StatsText`, `StateText`, `SetFormulaBarText` (the text of the status bar and formula bar), `NameHiddenAt`, `NamesJson`, `NamesXml`, `LoadJsonNames` (defined names), `GetEngine`, `GetCalcMode`, `SetCalcMode`, `GetDynamicArrays`, `SetDynamicArrays` (the calculation engine and its settings. Usually use `CalcMode` and `DynamicArrays`), `UniqueName`, `NearestVisible`, `SyncVisibility`, `SheetRenamedByTab`, `SheetMovedByTab` (operations of the sheet tabs), `ResyncFormulas`, `ApplyEdit`, `RenameRewrite`, `EnsureDomain`, `LoadTextTable`, `DataList`, `BookPasswordHash` (internal processing of formulas, names and files).

## R4. The screen components (button row, formula bar, sheet tabs, status bar)

The components inside TCsheetBook can also be placed separately anywhere on the form (→ 3.2). Connect any of them to **`Book`** (TCsheetBook) and they follow the current sheet. When only a TCsheet is placed, connect to `Sheet`.

| Component | Role (in Excel terms) | Names to use from the application |
|---|---|---|
| **TCsheetToolbar** | The button row (ribbon) for formats, insert and delete, freeze, sort and so on. When the width is not enough, it wraps by group and changes its height automatically | `AddButton(group, text, hint, handler[, width]): TSpeedButton`, `AddGroup: Integer`, `ButtonOf(command): TSpeedButton`, `GroupCount` (→ 9.1) |
| **TCsFormulaBar** | The name box (type an address or name and press Enter to go there) and the input field for the cell content (the formula bar) | `CancelFormulaBar`, `CommitFormulaBar`, `FormulaText`, `GoToRef('B5')`, `NameBoxText` |
| **TCsSheetTabs** | The sheet tabs. [+] adds, double-click renames, drag reorders, and a right-click menu. `Book` is required | `TabBar` (the tab component inside) |
| **TCsStatusBar** | The state ("Ready", "Enter"), the totals of the selected range (average, count, sum), and the zoom slider (the status bar) | `AddPanel(width): TLabel`, `EditText`, `ReadyText` (→ 9.3) |

## R5. Commands (Execute)

The button row, the right-click menu and the key operations call the same "commands". From code, you can call one with `Sheet.Execute(command)`, and read its state with `CommandEnabled` (is it usable now) and `CommandChecked` (is it in the pressed state) (→ 9.5). Every command works on the active cell or the selected range.

- During input, no command can be used.
- When `ReadOnly`, only copy, find and freeze can be used.

**Edit**

| Command | What it does |
|---|---|
| `cmClearAll` / `cmClearContents` / `cmClearFormats` | Clear everything, only the content, only the formats |
| `cmCopy` / `cmCut` / `cmPaste` | Copy, cut, paste |
| `cmFillDown` / `cmFillRight` | Copy down, copy right (Ctrl+D, Ctrl+R) |
| `cmFillSeries` | Show the window for creating a series |
| `cmFind` | Show the find window |
| `cmFormatPainter` | Copy the format (copy only the format to the range selected next) |
| `cmPasteFormats` / `cmPasteValues` | Paste only the formats, only the values |
| `cmSortAsc` / `cmSortDesc` | Sort ascending, descending |
| `cmUndo` / `cmRedo` | Undo, redo |
| `cmAutoAverage` / `cmAutoCount` / `cmAutoMax` / `cmAutoMin` / `cmAutoSum` | Put a formula of average, count, maximum, minimum or sum below (to the right of) the selected range (AutoSum) |
| `cmFillLeft` / `cmFillUp` | Copy left, copy up |
| `cmInsertFunction` | Show the Insert Function window (Shift+F3. The fx of the formula bar) |
| `cmSortCustom` | Show the Custom Sort window (sort by several columns) |

**Formats**

| Command | What it does |
|---|---|
| `cmAlignBottom` / `cmAlignMiddle` / `cmAlignTop` | Vertical alignment: bottom, middle, top |
| `cmAlignCenter` / `cmAlignLeft` / `cmAlignRight` | Horizontal alignment: center, left, right |
| `cmBold` / `cmItalic` / `cmStrike` / `cmUnderline` | Bold, italic, strikethrough, underline (apply to the range the opposite of the active cell) |
| `cmCondFormat` / `cmClearCondFormats` | Show the window to add a conditional formatting rule; delete the rules of the range |
| `cmCurrency` / `cmPercent` / `cmThousands` | Number formats of currency, percent and thousands separator |
| `cmDecimalDec` / `cmDecimalInc` | Decrease and increase decimal places |
| `cmFontGrow` / `cmFontShrink` | Make the text larger, smaller |
| `cmFormatDialog` | Show the Format Cells window (Ctrl+1) |
| `cmWrap` | Wrap text to show it all |
| `cmCurrencyEUR` / `cmCurrencyGBP` / `cmCurrencyUSD` | Number formats of euro, pound and dollar currencies (the ▼ of the currency button) |
| `cmIndentDec` / `cmIndentInc` | Decrease and increase the indent |
| `cmMerge` / `cmMergeAcross` / `cmMergeCenter` / `cmUnmerge` | Merge cells, merge across, merge and center, unmerge |
| `cmTableStyle` | Format as Table (shows the window to apply header and stripe formats) |

**Rows, columns and cells**

| Command | What it does |
|---|---|
| `cmAutoFitCol` / `cmAutoFitRow` | Fit the column width and row height to the content |
| `cmColWidth` / `cmRowHeight` | Show the window for column width and row height |
| `cmDeleteCells` / `cmDeleteCols` / `cmDeleteRows` | Delete cells, columns, rows |
| `cmFreezeFirstCol` / `cmFreezeTopRow` | Freeze the first column, the top row |
| `cmFreezeColsTo` / `cmFreezeHere` / `cmFreezeRowsTo` / `cmUnfreeze` | Freeze up to the selection, remove freezing |
| `cmHideCols` / `cmHideRows` / `cmShowCols` / `cmShowRows` | Hide and show columns and rows |
| `cmInsertCells` / `cmInsertCols` / `cmInsertRows` | Insert cells, columns, rows |

**Protection**

| Command | What it does |
|---|---|
| `cmLockCells` | Toggle the lock of the selected cells (make them uneditable when protected) |
| `cmProtectSheet` | Show the Protect Sheet window (if protected, remove it) |

**Comments and links**

| Command | What it does |
|---|---|
| `cmDeleteComment` / `cmEditComment` | Delete a comment; show the window to enter (edit) one |
| `cmDeleteHyperlink` / `cmEditHyperlink` | Delete a link; show the window to enter (edit) one. When entering, the text is made blue and underlined |

For the commands that show a window (such as `cmEditComment`), the part that shows the window is a virtual method (`AskComment`, `AskHyperlink`, `AskCondFormat`, `AskFillSeries`). By inheriting TCsheet and overriding them, you can replace them with the application's own windows.

## R6. Number formats (format codes)

A number format decides **how to show** the value of a cell. The value itself does not change (if you apply `#,##0` to 1234.5 it looks like `1,235`, but the value stays 1234.5, and 1234.5 is also used in calculations). The way of writing is the same as Excel's format codes (→ 5.2).

| Format code | Value | Display |
|---|---|---|
| `#,##0` | 1234.5 | `1,235` |
| `0.00` | 3.14159 | `3.14` |
| `"¥"#,##0` / `#,##0" yen"` | 1234 | `¥1,234` / `1,234 yen` |
| `0.0%` | 0.125 | `12.5%` |
| `yyyy/m/d` | 46357 | `2026/12/1` |
| `yyyy"年"m"月"d"日"` | 46357 | `2026年12月1日` (year, month, day with the Japanese characters) |
| `ggge"年"m"月"d"日" aaa` | 46357 | `令和8年12月1日 火` (Japanese era name and weekday) |
| `h:mm` / `yyyy/m/d h:mm` | 0.587 | `14:05` |
| `#,##0;[Red]-#,##0` | −500 | `-500` (in red) |
| `[>=1000000]0.0,,"M";[>=1000]0.0,"k";0` | 25000 | `25.0k` |
| `@` | 123 | `123` (as text) |

- **Sections**: if you separate with `;`, you can decide different forms for positive numbers, negative numbers, 0 and text, in that order.
- **Conditions** (`[>100]`), **colors** (`[Red]` and so on), **exponents** (`0.00E+0`), **fractions** (`# ?/?`) and **elapsed time** (`[h]:mm`) can also be written.
- **`m` and `mm`**: when immediately preceded by `h` or immediately followed by `s`, they mean "minutes"; otherwise "month".
- A format code that cannot be read is shown in the General form (the text of the format code is kept as it is).
- **Formats applied automatically**: if you type `¥1,000`, `10%`, `2026/12/1` or `9:30` into a cell whose number format is General, the value becomes a number, and a format (`"¥"#,##0`, `0%`, `yyyy/m/d`, `h:mm`) is applied automatically.

## R7. Key operations

| Key | What it does |
|---|---|
| Characters, Japanese input | Replace the content of the cell and start input |
| F2, double-click | Edit the current content (from the end) |
| Enter, Shift+Enter, Tab, Shift+Tab | Confirm and move down, up, right, left (the direction of Enter is `EnterMoves`. When a range is selected, move in order within the range) |
| Esc | Cancel input |
| Alt+Enter | A line break inside a cell |
| Delete | Clear the content of the range (keep the formats) |
| Arrows, Shift+arrow, Ctrl+arrow | Move, extend the range, go to the edge of the data |
| Ctrl+A, Ctrl+Space, Shift+Space | Select everything, the whole column, the whole row |
| Ctrl+C, X, V | Copy, cut, paste |
| Ctrl+Z, Y | Undo, redo |
| Ctrl+D, Ctrl+R | Copy the first row (column) down (right) |
| Ctrl+B, I, U, 5 | Bold, italic, underline, strikethrough |
| Ctrl+1 | The Format Cells window |
| Ctrl+Shift+4, 5, 3, 1 | Number formats of currency, percent, date, number |
| Ctrl++, Ctrl+- | The window to insert and delete cells (Ctrl++ is Ctrl+Shift+= or + on the numeric keypad) |
| Ctrl+F, Ctrl+H | Find, replace |
| Shift+F3 | The Insert Function window |
| Ctrl+wheel | Zoom in and out |

## R8. File formats

What each format can hold, what is not taken in when reading, and what cannot be written when saving are in Chapter 4 of the specification `TCsheet_Spec.md`. How to choose is in 7.1, and the formats and row limits are in 1.2.

## R9. The data layer (for programs without a screen. `uCsData`, `uCsDataFile`)

A list of the names used in the data layer of Chapter 10. Many of the names and meanings for reading and writing cells, formats and operations on ranges are the same as those of the TCsheet on screen (R2), so here we mainly list **the names only in the data layer, and those whose names differ**.

### R9-1. TCsWorkbook (the book)

| Name | Meaning |
|---|---|
| `DropSheet(sheet)` | Remove from the book (one made with `NewSheet` is deleted) |
| `Engine` | The calculation mechanism. `DefineName`, `NameCount`, `NameAt` (defined names), `Calculate`, `CalculateFull`, `CalcMode` |
| `LockStructure` / `BookHash` | Book protection (stops adding, deleting sheets and so on), the hash of the password |
| `NewSheet(name): TCsSheetData` | Make a sheet and add it. The book owns the sheet (do not Free it) |
| `SheetCount` / `SheetList` | The number of sheets, the list (in the order added) |

### R9-2. TCsSheetData (one sheet)

**The names that are the same as the TCsheet on screen**: `Cell[col, row]`, `CellA1['B3']`, `CellKind`, `CellNum`, `CellText`, `UsedRange`, `ApplyStyle`, `StyleAt`, `ClearAll`, `ClearContents`, `ClearFormats`, `InsertCells`, `DeleteCells`, `AutoFill`, `FillSeries`, `SeriesDefaults`, the names for comments, links, conditional formatting, rich text and images, `Undo`, `Redo`, `CanUndo`, `CanRedo`, `ClearUndo`, `BeginImport`, `EndImport`, `BeginUpdate`, `EndUpdate`. For their meaning, see R2.

**Names that differ, and those only in the data layer**

| Category | Name | Meaning (on the TCsheet on screen) |
|---|---|---|
| Bulk writing | `BeginOp` / `EndOp` | Make one undoable operation. Calculation also once at the end (`BeginGroup` / `EndGroup`). Can be nested |
| Size and look | `ColCount` / `RowCount` / `ResizeSheet(rows, columns)` | The number of columns and rows, and changing them (`SheetColCount` / `SheetRowCount`) |
| | `DefW` / `DefH` | The default column width and row height (`DefaultColWidth` / `DefaultRowHeight`) |
| | `FrozenCols` / `FrozenRows` / `ShowGridLines` / `ShowHeaders` / `Name` | Freezing, gridlines, headers, the name of the sheet |
| Writing | `WriteCell(col, row, text): Boolean` | Write inside `BeginOp`. True if the value changed |
| Borders | `ApplyBorder(range, how to draw, line, color)` | Borders (`SetBorderPreset`) |
| Structure | `Fill(range, fdDown and so on)` | Copy down, right, up, left (`FillDown` / `FillRight`) |
| | `MergeRange(range, out merge)` / `UnmergeRange(range, out range)` | Merge, unmerge (`MergeCells` / `UnmergeCells`) |
| | `SetHidden(isColumn, range, hide)` | Hide and show columns and rows (`HideCols` and so on) |
| | `SortRange(range, key column, ascending, has header)` / `SortRangeEx(range, settings)` | Sort (`Sort` / `SortEx`) |
| Find, replace, move | `CountMatches(text, settings[, range]): Int64` | The number of matching cells (the same as `CountMatches` of the TCsheet on screen). The settings (`TCsFindOptions`) are `cfMatchCase` (distinguish case), `cfWholeCell` (the whole cell), `cfRegExp` (regular expression), `cfInDisplay` (by the displayed text) |
| | `FindCell(text, settings, range, start col, start row, out col, out row): Boolean` | Find the first matching cell after the start cell |
| | `ReplaceAll(search, replacement, settings[, range]): Int64` | Replace all the matching cells and return the number replaced. Text inside formulas is also replaced |
| | `MoveRange(range, target col, target row): Boolean` | Move a range. References in formulas to the moved cells are fixed |
| Row limit | `CsSetRowLimit(rows)` / `CsMaxRows` / `CsNoRowLimit` / `CsExcelMaxRows` | Decide the row limit without a screen. The default is `CsExcelMaxRows` (1,048,576), and `CsNoRowLimit` means no limit (→ 10.5) |
| Protection, visibility | `ProtectAllow` / `ProtectHash` / `SheetProtected` / `Visibility` | The state of protection, the visibility of the sheet (`svVisible` and so on). For passwords, `CsPasswordHash` and `CsPasswordOk` |
| Notification | `AddListener(handler)` / `RemoveListener(handler)` | Add and remove a handler that receives the kind and range of a change (the TCsheet on screen redraws with this) |
| Formulas | `SpillAnchor` / `SpillInfo` | Information on spilling (→ 8.6) |
| | `Book` | The book it belongs to |

### R9-3. Files (`uCsDataFile`)

| Format | Name | Meaning |
|---|---|---|
| Own format | `CsLoadBookFile(book, file[, out Report])` / `CsSaveBookFile(book, file[, out Report])` | The format is decided by the extension (the same as `LoadFromFile` of TCsheetBook. A .csv goes to the first sheet). Reading replaces all the sheets of the book (except .csv). For streams, `CsLoadBook` / `CsSaveBook(book, stream)` |
| | `CsLoadSheetFile` / `CsSaveSheetFile` | One sheet, as a book of only one sheet |
| | `CsExportSheetJson` / `CsImportSheetJson` | One sheet as one JSON object |
| CSV | `CsLoadCsv(sheet, file, col, row, character code)` / `CsSaveCsv(sheet, file[, range], character code)` | Reading returns the number of values that did not fit (`CsLoadCsvEx` also returns the range read) |
| HTML | `CsHtmlText(sheet, range, …)` / `CsLoadHtml(book, file)` / `CsSaveHtml(sheet, file, …)` | `CsHtmlText` turns a range into HTML text (for the clipboard and so on). Reading makes a sheet per table |
| Markdown, Wiki | `CsLoadMarkdown` / `CsMarkdownText` / `CsSaveMarkdown` / `CsLoadWiki` / `CsSaveWiki` / `CsWikiText` | Used the same as HTML |
| ods | `CsLoadOds(book, file)` / `CsSaveOds(book, file[, font, size])` | Used the same as xlsx |
| xls | `CsLoadXls(book, file)` / `CsSaveXls(book, file[, font, size])` | `CsSaveXls` also returns a report of what could not be written (the receiver does Free) |
| xlsx | `CsLoadXlsx(book, file)` / `CsSaveXlsx(book, file[, font, size])` | The standard font is Calibri 11. Reading returns a report (`TCsXlsxReport`) |
| Others | `CsIsValidSheetName(name)` | Whether it follows the rules for sheet names (1 to 31 characters; `\ / ? * [ ] :` cannot be used) |

## R10. TCsDBLink (the component that connects to a database. `uCsDBLink`)

How to use it is in Chapter 11. It is an invisible component placed on the form ([cx/ext] in the palette).

**What to connect to**

| Name | Default | Meaning |
|---|---|---|
| `DataSet` | | The table to connect (`TDataSet`. Keep it open) |
| `KeyField` | empty | The name of the field that tells rows apart. If empty, the 1st field |
| `Sheet` | | The sheet to show (TCsheet) |

**Behavior**

| Name | Default | Meaning |
|---|---|---|
| `ExtraRows` | 1000 | The number of rows left empty below the rows read (the place to write rows to add) |
| `Options` | all | `doAllowDelete`: delete from the DataSet the rows that disappeared from the sheet. `doAllowInsert`: add the rows written in the empty rows. `doHeader`: show the column names in row 1, bold and frozen. `doLockKey`: lock the header and the key, and protect the sheet |
| `WriteMode` | `dwOnApply` | `dwImmediate`: write only the changed row every time it changes. `dwOnApply`: write in bulk with `Apply` (→ 11.4) |

**Methods**

| Name | Meaning |
|---|---|
| `Apply: Integer` | Write the content of the sheet to the DataSet (up to `Post`), and return the number of rows written (edited + added + deleted) |
| `DeleteRows(row1, row2)` | Delete rows of the sheet and also the rows of the DataSet (even without `doAllowDelete`) |
| `FieldOfCol(col): TField` | The field of a column (nil if none) |
| `Load` | Show all the rows of the DataSet on the sheet (the previous content of the sheet is cleared. The undo records are cleared too) |
| `RowOfKey(key): Integer` | The row of a key (−1 if none) |

**State** (read-only)

| Name | Meaning |
|---|---|
| `DeletedCount` / `InsertedCount` / `SkippedCount` / `UpdatedCount` | The number of rows deleted, added, skipped and edited in the latest `Apply` |
| `Modified` | Whether the sheet changed after `Load` or `Apply` (with `dwImmediate`, always False) |

**Events**

| Name | When it occurs |
|---|---|
| `OnAfterApply(Sender)` | After `Apply` (with `dwImmediate`, every time it writes). Send to the database here |
| `OnAfterLoad(Sender)` | After `Load` |
| `OnApplyError(Sender, row, exception, var action)` | A row could not be written. If you set `action` to `deSkip`, that row is skipped and it continues (the default `deAbort` stops with the exception `ECsDBLink`) |

---

# Appendices

## Appendix A. Correspondence with Excel VBA

This is the correspondence for writing in TCsheet what you used to write in Excel VBA. Be careful about **the order of the numbers (column, row) and counting from 0** (→ D-1).

**Cells**

| Excel VBA | TCsheet | Description |
|---|---|---|
| `Range("B3").Value = 10` | `Sheet.CellA1['B3'] := '10';` | What you write is always text (→ 4.2) |
| `Cells(3, 2).Value` | `Sheet.Cell[1, 2]` | VBA is (row, column) from 1; TCsheet is [column, row] from 0 |
| `Range("B3").Formula = "=A1*2"` | `Sheet.CellA1['B3'] := '=A1*2';` | Formulas are written the same (→ Chapter 8) |
| `Range("B3").Text` | `Sheet.CellText(1, 2)` | The displayed text |
| `Range("B3").Value` (as a number) | `Sheet.CellNum(1, 2)` | The number |
| `Range("A1:C3").ClearContents` | `Sheet.ClearContents(Sheet.RangeOf('A1:C3'));` | |
| `ActiveSheet.UsedRange` | `Sheet.UsedRange` | |
| `ActiveCell.Row` | `Sheet.ActiveRow + 1` | TCsheet counts from 0 |

**Formats**

| Excel VBA | TCsheet |
|---|---|
| `Range("A1").Font.Bold = True` | `SetFont(…)` or `ApplyStyle(range, CsPatch([spBold]) …)` (→ 5.2, 5.3) |
| `Range("A1").Interior.Color = vbYellow` | `Sheet.SetFill(Sheet.RangeOf('A1'), clYellow);` |
| `Range("B:B").NumberFormat = "#,##0"` | `Sheet.SetNumberFormat(Sheet.RangeOf('B:B'), ncNumber, '#,##0');` |
| `Columns("B").ColumnWidth` | `Sheet.ColWidths[1]` (px) |
| `Range("A1:C1").Merge` | `Sheet.MergeCells(Sheet.RangeOf('A1:C1'));` |
| `ActiveWindow.FreezePanes` | `Sheet.FrozenRows := 1;` |

**Sheets, books and files**

| Excel VBA | TCsheet |
|---|---|
| `Worksheets("Sales")` | `Book.ByName('Sales')` |
| `Worksheets.Add` | `Book.AddSheet('name')` |
| `ActiveSheet` | `Book.ActiveSheet` |
| `Workbooks.Open "a.xlsx"` | `Book.LoadFromXlsx('a.xlsx')` (→ 7.3) |
| `ActiveWorkbook.SaveAs "a.xlsx"` | `Book.SaveToXlsx('a.xlsx')` (→ 7.2) |
| `ActiveWorkbook.Names.Add` | `Book.DefineName('TaxRate', '=0.1')` |

**Operations**

| Excel VBA | TCsheet |
|---|---|
| `Application.ScreenUpdating = False` | `Sheet.BeginUpdate` to `EndUpdate` (→ 4.4) |
| `Application.Calculation = xlCalculationManual` | `Sheet.CalcMode := cmManual;` (→ 8.8) |
| `Application.Calculate` | `Sheet.Calculate` |
| `Range("A1:B100").Sort Key1:=Range("A1")` | `Sheet.Sort(Sheet.RangeOf('A1:B100'), 0, True, True);` (→ 6.2) |
| `Rows(3).Insert` | `Sheet.InsertCells(Sheet.RangeOf('3:3'), shEntireRow);` |
| `Range("A1").AutoFill Range("A1:A10")` | `Sheet.AutoFill(Sheet.RangeOf('A1'), Sheet.RangeOf('A1:A10'));` |
| `Cells.Find("apple")` | `Sheet.FindNext('apple', [])` (→ 6.4) |
| The `Worksheet_Change(Target)` event | `Book.OnRangeChanged` (the changed range comes in), `OnCellChange` (→ 9.4) |

## Appendix B. Revision history

- Version 4.20 (2026-12-08: The descriptions of shapes and charts (9.9, 9.10 and others) were moved to a separate draft file, `TCsheet_ShapeChart_Draft.md`. 9.7 became "Registering commands, and print settings". Pasting and putting out images on the clipboard are kept as they are)
- Version 4.19 (2026-12-08: images on the clipboard; line ends and connection points)
- Version 4.18 (2026-12-08: formats and copying for shapes and charts; the shape / chart / print preview buttons in the button row; the font list)
- Version 4.17 (2026-12-08: added the reason for making it and the relationship with Excel to "Introduction". Adjusted 1.3 to the fact that shapes, charts, print preview and PDF can be used. The history at the top was reduced to the latest only)
- Version 4.16 (2026-12-08: reorganization of the packages. It became `cxgrid` and `cxgriddsgn`, and the old `cxsheet` and `cxsheetdsgn` were merged into them. `cxsheetcore` without a screen and the 6 for printing, shapes and charts remain separate. Existing projects should change the name of the required package to `cxgrid`)
- 4.15 (2026-12-08: added the chart component (9.10). 13 kinds; placed from a range of the sheet; the chart window; writing to and reading from xlsx; PDF)
- Version 4.14 (2026-12-08: added underline; the shapes of thick arrows pointing left, up, down, left-right and up-down; and the report of the points of shapes dropped when reading an xlsx (rotation, gradients, theme colors, unknown shapes). Made the styles of start and end points 11 kinds: none, 4 arrows, 2 circles, 2 diamonds, 2 squares. 2026-12-07: added the shape component: package cxsheetshape (8 insert commands and the shape window) and cxsheetshapecore (the data of shapes, how they are drawn, reading and writing of .cxls and xlsx. Usable without a screen too). Rectangle, rounded rectangle, ellipse, triangle, right arrow, line, arrow line, text box. They also appear in print preview and PDF. 9.9 and Chapter C. 2026-12-07)
- Version 4.13 (added the print preview and PDF components: package cxsheetprint (the preview window, the print settings window and the command "Print Preview") and cxsheetprintcore (layout, drawing cells, PDF. Usable without a screen too). The default font of PDF is the bundled BIZ UDGothic (OFL version); other fonts are set in `CsPdfFonts.ini`. It does not print on paper. 9.8 and Chapter C. 2026-12-07)
- Version 4.12 (v1.1. Added the sockets for plugging in drawing, chart and printing components: floating objects `TCsObj` (add, move, delete, stacking order, undo, move with insertion of rows and columns, unknown kinds are not lost), the drawing target `TCsPainter`, the print settings `PageSetup`, the print area and repeated titles (read and written in xlsx and .cxls), editing per kind and registration of commands. The existing behavior is not changed. 9.7. 2026-12-07)
- Version 4.11 (Made scrolling 3 to 4 times faster. The redraw for one wheel notch on a screen filled with cells went from 70–85 ms to 16–23 ms (at a Full HD size, from 130–160 ms to 30–45 ms). Only the inside of the drawing method changed; how to use it does not change. The spacing between the characters of pairs such as "To" in Latin letters may differ by 1 pixel (because they are drawn without kerning). The measurements and how they were measured are in 3.6 of the specification. 2026-12-07)
- Version 4.10 (Made `SaveToFile` and `LoadFromFile` decided by the extension: .cxls, .xlsx, .xls, .ods for all the sheets; .csv, .html, .md, .wiki for the current sheet only (when reading, html, md and wiki make a sheet per table). An unknown extension or unreadable content is `ECsFormat`. Added the form with a report (`out Report`). The methods for each format are as they were. One sheet (TCsheet) handles only .cxls and .csv. Without a screen, `CsSaveBookFile` and `CsLoadBookFile`. 2026-12-06)
- Version 4.9 (Dropped the former own format .csheet (JSON text). The own format is only .cxls. Saving is always .cxls; the "form" argument of `SaveToStream` and `sfCsheetJson` were abolished. 2026-12-06)
- Version 4.8 (Moved the comparison, speed, details of file formats and differences from Excel to the specification `TCsheet_Spec.md`. Chapter 12 and R8 of the manual became guides to the specification. 8.11 became the explanation of the classes (Specification, Limitation, Cannot be matched, Unconfirmed) and a guide to the specification. 2026-12-06)
- Version 4.7 (Made the row limit 1,048,576 rows on screen and no limit by setting without a screen (1.1). Added the number of rows per extension to 1.2, the procedure for large data without a screen to 10.5, and the measurements for 10 million rows to 12.2.9. Added `CsSetRowLimit`, `CountMatches`, `ReplaceAll` and `MoveRange` to R9. 2026-12-06)
- Version 4.6 (Added to 1.1 the reasons for the 1,048,576-row limit (the same meaning as Excel, the file formats, the internal design) and the limits of similar products (Excel, LibreOffice, Gnumeric, Google Sheets, DevExpress, Apache POI, HyperFormula, FPSpreadsheet). 2026-12-06)
- Version 4.5 (Added to 12.2.8 the result of comparing with Excel and FPSpreadsheet at 1 million rows. 2026-12-06)
- Version 4.4 (Moved TCsheet to cx/grid in the palette (the page for grid components. Package cxgridsdsgn). Fixed Chapter C. 2026-12-06)
- Version 4.3 (Because the packages were reorganized, rewrote Chapter C "Getting ready to use it" with the new packages (cxsheet, cxsheetcore, cxsheetdsgn). 2026-12-06)
- Version 4.2 (Made the own format the binary .cxls (1.2, Chapter 7, R8, R9). Added the component TCsDBLink that connects to a database, and rewrote Chapter 11 as its usage (the former example of connecting in code remains in 11.8). Added R10. The event of changed ranges `OnRangeChanged` and `LastChangedRange` (9.4, R2, R3, Appendix A). Made the functions 362 (8.11, 12.1). Added to 12.2 the size and speed of .cxls (12.2.6) and the reasons for operations slower than Excel (12.2.7). Removed database rows from 1.3. 2026-12-06)
- Version 4.1 (Reorganized into 4 parts: Part 1 "Limits" (the number and size of sheets, file formats that can be read and written, what it cannot do); Part 2 "How to use it" into 2-1 Using it on screen (the new Chapter 2), 2-2 Using it from a program (Chapters 3–9), 2-3 Without a screen (Chapter 10), 2-4 Database front end (the new Chapter 11, with an example of reading and writing with a TDataSet); Part 3 "Features" (Chapter 12: comparing the number of functions, speed and others with FPSpreadsheet and Excel. The speed part was moved from the former R9). Accordingly, the former Chapters 1–8 became 3–10, and R10 became R9. Added to R5 the missing commands (AutoSum, merge, indent, protection and so on). 2026-12-06)
- Version 4.0 (Rewrote everything as a user manual: the Introduction (what TCsheet is, the components and their roles, preparation, writing conventions), Part 1 into 8 chapters by purpose (explanations of meaning, purpose and reasons, with examples), a chapter on formulas (how to write them, references, operators, error values, examples of functions), Part 2 into lists by category and in alphabetical order, and Appendix A (correspondence with Excel VBA). Removed the multicore part of R9 and how to re-measure. 2026-12-05)
- Version 3.4 (Reworked R9 "Guide to size and speed" into a comparison of measurements: the conditions measured, an explanation of the test data, the times of TCsheet (screen, without a screen), FPSpreadsheet and Excel, multicore (calculating formulas side by side. Times per number of threads), notes on reading, and how to re-measure. 2026-12-05)
- Version 3.3 (Excel verification: checked against Excel 2021 with the test formulas, and fixed the differences (the form of turning numbers into text, the error of the last addition and subtraction, odd roots of negative numbers, the text of times, INDIRECT of R1C1, negative OFFSET, the simplified form of ROMAN and others). Added "Comparison table with Excel's functions" to the chapter on formulas. 2026-12-05)
- Version 3.2 (Reading xlsx: keep leading spaces in text and text of only spaces; text that looks like a number or formula is kept as text by adding ' (the same as xls and ods); also fixed the dates of formula results in the 1904 system. 2026-12-05)
- Version 3.1 (What was left of stage F9: mouse operations on images (click to select, drag to move, handles to resize, Shift to keep the ratio, Delete to remove. `SelectedImage`, `ImageHandleAt`), drawing rich text with wrapping and line breaks as runs, rich text in input (the runs remain even when edited with F2; select in input and Ctrl+B, I, U, 5), images in HTML (written as data URI; data URIs and local files are read). 2026-12-05)
- Version 3.0 (What was left of stage F6: creating a series `FillSeries`, `SeriesDefaults`, and the command `cmFillSeries` (the ▼ of Fill "Series..."). Add, multiply, dates (day, weekday, month, year), autofill, increment, stop value, and trend prediction. Behavior is the same as Excel. Sequences mixed with the fill handle (`1,abc` → `2,abc,3`) were also matched to Excel. 2026-12-05)
- Version 2.9 (What was left of stage F5: data bars (`cfDataBar`) and icon sets (`cfIconSet`. 17 kinds) of conditional formatting. `CsSetIcons`, `CondVisualAt`, `TCsCondVisual`. Read and written in xlsx, ods and the own format, and drawn. Cannot be written to xls. 2026-12-05)
- Version 2.8 (Stage F12: reading and writing Markdown tables and Wiki (MediaWiki) tables: `TCsheetBook.SaveToMarkdown`, `LoadFromMarkdown`, `SaveToWiki`, `LoadFromWiki`; without a screen `CsMarkdownText`, `CsSaveMarkdown`, `CsLoadMarkdown`, `CsWikiText`, `CsSaveWiki`, `CsLoadWiki`. Writing is the current sheet (formulas become values), reading makes a sheet per table. 2026-12-05)
- Version 2.7 (Stage F9: sorting by several keys `SortEx` and the "Custom Sort" window, hidden sheets `HideSheet` and `UnhideSheet`, protection of sheets and books `ProtectSheet`, `ProtectBook` and cell locking, drawing rotated and vertical text, rich text `SetRichText` and `RichAt`, images `AddImage` and `AddImageFile`. Read and written in xlsx, ods, xls and csheet (xls and HTML cannot write images). 2026-12-05)
- Version 2.6 (Reading and writing HTML tables: `TCsheetBook.SaveToHtml` (the current sheet) and `LoadFromHtml` (a sheet per `<table>`); without a screen `CsSaveHtml`, `CsLoadHtml`, `CsHtmlText` (a range as HTML text) and `TCsHtmlSource`. Values, formulas, formats, number formats, column widths and row heights, merging, comments, links and freezing. HTML written by Excel and LibreOffice is also read)
- Version 2.5 (Reading and writing xls (the Excel 97–2003 format): `TCsheetBook.SaveToXls` and `LoadFromXls`; without a screen `CsSaveXls`, `CsLoadXls`, `CsWriteXls` and `TCsXlsSource`. Values, formulas, formats, number formats, column widths and row heights, merging, comments, links, defined names, conditional formatting (cell value and formula) and freezing. What is outside 65536 rows and 256 columns is told in the save report)
- Version 2.4 (Reading and writing ods (OpenDocument spreadsheet; the format of LibreOffice Calc): `TCsheetBook.SaveToOds` and `LoadFromOds`; without a screen `CsSaveOds`, `CsLoadOds`, `CsWriteOds` and `TCsOdsSource`. Values, formulas, formats, number formats, column widths and row heights, merging, comments, links, defined names, conditional formatting and freezing)
- Version 2.3 (Fill handle and series: dragging the square at the bottom right of the selected range continues numbers (linear), dates (day, month, year), names of weekdays and months, the sexagenary cycle, and text containing a number such as "Item1". Ctrl swaps copy and series. Double-click fills to the end of the neighboring column. `AutoFill`, `FillHandle`, `FillHandleRect`, `TCsAutoFillMode`)
- Version 2.2 (Conditional formatting: `AddCondRule`, `DeleteCondRule`, `ClearCondRules`, `CondRuleCount`, `CondRule`, `CondStyleAt`, the commands `cmCondFormat` and `cmClearCondFormats`. Cell value, formula, top and bottom, average, duplicate and unique, text, blanks, errors, color scale. Read and written in xlsx and the own format)
- Version 2.1 (Hyperlinks: `HyperlinkAt`, `HyperlinkTarget`, `SetHyperlink`, `ClearHyperlinks`, `HyperlinkCount`, `FollowHyperlink`, `OnHyperlinkClick`, the commands `cmEditHyperlink` and `cmDeleteHyperlink`. Opened by clicking. Read and written in xlsx and the own format)
- Version 2.0 (Comments (Excel's notes): `CommentAt`, `SetComment`, `ClearComments`, `CommentCount`, `CommentShown`, the commands `cmEditComment` and `cmDeleteComment`. Read and written in xlsx and the own format)
- Version 1.9 (Use without a screen: U7 and R10. The data layer `uCsData` and `uCsDataFile`, and the sample `csheet_headless`)
- Version 1.8 (Added 11 functions: ISREF, AREAS, FORMULATEXT, ISFORMULA, HYPERLINK, INFO, LENB, LEFTB, RIGHTB, MIDB, DOLLAR. 233 functions)
- Version 1.7 (Added LAMBDA, and MAP, REDUCE, SCAN, BYROW, BYCOL, MAKEARRAY. 222 functions)
- Version 1.6 (Added 19 functions: financial PMT, PV, FV, NPER, RATE, NPV, IRR; statistics CORREL, SLOPE, INTERCEPT, FORECAST, TREND, FREQUENCY; TEXTSPLIT, WRAPROWS, WRAPCOLS, REGEXTEST, ADDRESS. 215 functions)
- Version 1.5 (Added 48 functions: ISNA, ISEVEN, N, TYPE, LOG10, EXP, MROUND, trigonometric functions, CEILING.MATH, GCD, TEXTAFTER, FIXED, NUMBERVALUE, ROMAN, WEEKNUM, YEARFRAC, MAXA and others. 196 functions)
- Version 1.4 (Defined names: `=SUM(Sales)`, the name box, `DefineName`, `RenameName`, `DeleteName`. Names in formulas keep the case as entered)
- Version 1.3 (21 commonly used functions: ISNUMBER, ISERROR, ISTEXT, IFNA, NA, SQRT, POWER, CEILING, FLOOR, TRUNC, SIGN, PI, LN, LOG, CONCATENATE, CHAR, CODE, TEXTBEFORE, TRUE, FALSE, XOR)
- Version 1.2 (INDIRECT, OFFSET, RAND, RANDBETWEEN)
- Version 1.1 (LET and array building: HSTACK, VSTACK, TAKE, DROP, CHOOSECOLS, CHOOSEROWS, TOCOL, TOROW, EXPAND)
- Version 1.0 (Dynamic array functions: SEQUENCE, TRANSPOSE, SORT, SORTBY, FILTER, UNIQUE, RANDARRAY)
- Version 0.9 (Spilling: the result array spreads to the cells on the right and below. `A1#`, `SpillRange`, `SpillAnchor`, `#SPILL!`)
- Version 0.8 (Dynamic arrays: array constants, `@`, calculation between ranges, `DynamicArrays`)
- Version 0.7 (Added the functions of phase 4: statistics, ranking, SUBTOTAL, AGGREGATE)
- Version 0.6 (Added the functions of phase 3: dates, times, the rest of text, TEXT, TEXTJOIN)
- Version 0.5 (Added the functions of phase 2: conditional totals, branching, table lookup, position)
- Version 0.4 (Addresses in formulas are now fixed by insert, delete, copy, sort and renaming a sheet)
- Version 0.3 (Formulas began to be calculated. Added the section "Formulas (calculation)" at the end)
- Version 0.2
