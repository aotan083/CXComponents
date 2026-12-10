# CX Components

![Component palette (CX)](demo/Lazarus/20261028-122432-コンポーネントパレット.jpg)

![Component palette (EXT)](demo/Lazarus/20261208-071245-extパレット.jpg)

![Component palette (Grid)](demo/Lazarus/20261208-071321-cxgridパレット.jpg)

I love Delphi and Lazarus and use them all the time. However, in Japan almost nobody knows Lazarus, and very few people use it. When I looked for the tools I wanted, I couldn't find them in Japan. So I built them myself and use them.

This is a set of components for Lazarus (Free Pascal). Just place them on a form and you can use Explorer-style file operations, a tabbed browser, a tabbed editor (Monaco and SynEdit), Markdown preview, bookmark management, and also input fields, grids, and an Excel-like spreadsheet (TCsheet).

Currently there is only a Windows version. For usage, please see the Usage documents. My English is weak, so the comments in the code are still in Japanese.

CX Components is developed and maintained by an individual. Support and customization are available (see [Support](#support)). We are looking for sponsors, companies, and organizations who can support this project.

---
Author: aotan083 / License: MIT

[English Documentation](README.md) | [日本語ドキュメント](README.ja.md)

* Interactive AI Documentation (Q&A Portal)
* **AI Manual Portal** is now available. You can directly ask the AI questions and search for information about component combinations and property specifications.

 [Interactive AI Documentation](https://notebook.google.com/notebook/56c78d45-c7c5-4f17-9a81-c83314215247)

---

## Chapter 1: Overview of CX Components

The following chapters explain the components grouped by purpose. For detailed usage, see the Usage document of each component.

| Chapter | Contents | Components |
|---|---|---|
| Chapter 2 | File operations and search | TCTreeView, TCListView, TCAddressBar, TCSearchBox, TCFindFile, TCGrepFile |
| Chapter 3 | Images | TCImage, TCImageList, TCCapture |
| Chapter 4 | Editors, file tree, and bookmarks | TCSynEdit, TCsEditor, TCMonacoEditor, TCStatusBar, TCFileTree, TCBookmark, TCPreview |
| Chapter 5 | Browser | TCTabBrowser |
| Chapter 6 | AI and command execution | TCcmd, TCaiClient |
| Chapter 7 | Layout and splitting | TCSideBar, TCExpandPanel, TCSplitter, TCPairSplitter, TCCheckListBox, TCGroupBox, TCCheckGroupBox |
| Chapter 8 | Tabs and extended controls | TCTitleBar + TCPageControl, TCTabBar |
| Chapter 9 | Input, grids, and spreadsheet | TCedit, TCgrid, TCeditGrid, TCgDBLink, TCsheet (TCsheetBook, TCsheetToolbar, TCsFormulaBar, TCsSheetTabs, TCsStatusBar), TCsDBLink |

### Components

| Component | Contents | Usage |
|---|---|---|
| TCTreeView | The same folder tree as the left side of Explorer | [Usage](docs/en/TCTreeView_Usage.md) |
| TCListView | The same file list as the right side of Explorer | [Usage](docs/en/TCListView_Usage.md) |
| TCAddressBar | The Explorer address bar (breadcrumbs, a ">" list of the folders below, typing a path, back / forward / up / refresh, recent locations). It works just by connecting it to TCListView and TCTreeView | [Usage](docs/en/TCAddressBar_Usage.md) |
| TCSearchBox | The Explorer search box. Press Enter to search a folder by name (contains, wildcard, regular expression) and show the result in TCListView. It works just by connecting it to TCListView and TCTreeView | [Usage](docs/en/TCSearchBox_Usage.md) |
| TCFindFile | A non-visual component that searches files and folders by name. It searches in a separate thread and delivers the results little by little. Used by TCSearchBox; it can also be used on its own | [Usage](docs/en/TCFindFile_Usage.md) |
| TCGrepFile | A non-visual component that searches the files in a folder by the text inside them (grep search). It narrows the files by name (`*.pas;*.lfm`) and searches lines by contains or regular expression. Results are in the form "path(line number): text" and are received with `OnFound` or written to a file. `TagJump` of TCMonacoEditor and TCsEditor jumps to that line | [Usage](docs/en/TCGrepFile_Usage.md) |
| TCImage | An image used just like TImage, which handles bmp, jpg, png, svg, tif and ico. It reads and saves by the format of the extension, and can convert the format when saving (bmp to jpg, etc.; svg is read-only) | [Usage](docs/en/TCImage_Usage.md) |
| TCImageList | An image list used just like TImageList. Images can be added from image files, a TCImage, or a folder (svg and transparency are supported). It can be used as it is for `Images` of TCPageControl, TCSideBar and others | [Usage](docs/en/TCImage_Usage.md) |
| TCCapture | A non-visual component that captures the desktop screen and saves it to an image file. The range is the whole desktop, the active window, or any rectangle. It creates the destination folder if it does not exist | [Usage](docs/en/TCCapture_Usage.md) |
| TCFileTree | Shows folders and files in a single tree rooted at a specified folder (usable like the VS Code Explorer; TCListView is not needed. Just connect it to TCMonacoEditor, TCsEditor, or TCTabBrowser, and you can open files by double-clicking or from the right-click menu) | [Usage](docs/en/TCFileTree_Usage.md) |
| TCSynEdit | An editor that adds file read/write, color schemes (including VS Code light and dark), syntax coloring by file extension (including Markdown), and a right-click menu to TSynEdit | [Usage](docs/en/TCSynEdit_Usage.md) |
| TCCheckListBox | A TCheckListBox that allows only one check at a time | [Usage](docs/en/TCCheckListBox_Usage.md) |
| TCGroupBox / TCCheckGroupBox | A group box whose child controls do not disappear, and a group box with a checkbox in its caption | [Usage](docs/en/TCGroupBox_Usage.md) |
| TCSideBar | An icon column like Edge's and a panel that opens and closes | [Usage](docs/en/TCSideBar_Usage.md) |
| TCExpandPanel / TCRollout | Expandable panels with title bars, like the VS Code Explorer (top, bottom, left, right; multiple panels can be stacked; animation; buttons and a menu on the right side; resize panels by dragging the boundary) | [Usage](docs/en/TCExpandPanel_Usage.md) |
| TCSplitter | A splitter that shows a blue line on hover and while dragging (used like TSplitter; the color and cursor can be set) | [Usage](docs/en/TCSplitter_Usage.md) |
| TCPairSplitter | A TPairSplitter-style splitter with two sides, where each side can be hidden or shown (hiding one makes the other fill the whole area; showing it restores both). A blue line appears on mouse over and while dragging, and the splitter can also be dragged at design time | [Usage](docs/en/TCPairSplitter_Usage.md) |
| TCPageControl / TCTitleBar | Browser-style tabs, and a title bar where tabs can be arranged | [Usage](docs/en/TCPageControl_Usage.md) |
| TCTabBar | A tab strip without pages (for example, the tabs of an editor; the application switches the screen) | [Usage](docs/en/TCTabBar_Usage.md) |
| TCTabBrowser | A tabbed web browser using WebView2 | [Usage](docs/en/TCTabBrowser_Usage.md) |
| TCMonacoEditor / TCMFindDialog | An editor based on WebView2 and Monaco Editor (with built-in tabs, preview, search, and printing), and 25 standard actions | [Usage](docs/en/TCMonacoEditor_Usage.md) |
| TCsEditor / TCsFindDialog | An editor that holds multiple TCSynEdit instances in tabs. Usage is the same as TCMonacoEditor (including search and replace dialogs, minimap, and detachable tabs). 25 standard actions | [Usage](docs/en/TCsEditor_Usage.md) |
| TCPreview | Preview (Markdown and code) and printing (save as PDF) for TCsEditor. Placed separately from the editor, and can be shared by multiple editors | [Usage](docs/en/TCPreview_Usage.md) |
| TCStatusBar | A status bar that shows the state of an editor just by linking it: insert / overwrite, line and column, character encoding, selected characters and total lines, and language. TCMonacoEditor, TCSynEdit and TCsEditor are supported. Linking TCListView, TCFileTree or TCSearchBox also shows the item count, the selected path, or the search count in its message panel | [Usage](docs/en/TCStatusBar_Usage.md) |
| TCcmd | A command prompt in a form (emulates cmd.exe, PowerShell, ssh, vi, etc.; redirection and pipes work; log and command history files; `RunCapture` returns the result of a command) | [Usage](docs/en/TCcmd_Usage.md) |
| TCaiClient | A non-visual component that calls an AI API. It sends text and attached files (text, CSV, PDF, images) and receives the answer as a string. `AskAndWaitText` (plain prose) and `AskAndWaitMD` (Markdown) wait for the answer and return it (the screen does not freeze while waiting). Congestion and rate limiting are retried automatically. The API key is kept in an environment variable. Five AIs are supported: Gemini, Ollama (an LLM that runs on your own PC), ChatGPT, Meta, and Claude (connection to ChatGPT, Meta, and Claude has been confirmed) | [Usage](docs/en/TCaiClient_Usage.md) |
| TCBookmark | Bookmark management like Firefox's (opens links in TCTabBrowser or TCMonacoEditor) | [Usage](docs/en/TCBookmark_Usage.md) |
| TCedit | An input field where you can specify the data type (string, integer, decimal, currency, percentage, date, time, date-time, boolean), the format, and input restrictions. The value is read and written with `Value`. Without focus it shows the formatted text (`¥1,234`); with focus, an easy-to-edit form (`1234`) | [Usage](docs/en/TCedit_Usage.md) |
| TCgrid | A grid for "viewing" data. It can load (CSV and others), sort, filter, search, replace, copy and save. Usable even with about 1 million rows | [Usage](docs/en/TCgrid_Usage.md) |
| TCeditGrid | A grid that adds row editing (new, modify, delete, paste) to TCgrid. You can choose an input part for each cell (input field, drop-down, radio, check, and so on) | [Usage](docs/en/TCeditGrid_Usage.md) |
| TCgDBLink | A non-visual component that connects a database table (TDataSet) to TCeditGrid / TCgrid. It shows the table and writes back what the user changed | [Usage](docs/en/TCgDBLink_Usage.md) |
| TCsheet / TCsheetBook and others | A spreadsheet that works like an Excel sheet. Formulas (362 functions), formatting, sorting, find and replace, undo, multiple sheets, and conditional formatting. It reads and writes xlsx, ods, xls, CSV, HTML, Markdown and its own format (.cxls). Placing just one TCsheetBook adds the toolbar, formula bar, sheet tabs, and status bar. It also works in programs without a screen. Print preview and PDF output are in a separate package. With TCsDBLink you can show and edit a database table | [Usage](docs/en/TCsheet_Usage.md) |
| CXLang (Japanese/English switching) | Switches all on-screen text of every component (menus, buttons, messages) between Japanese and English. Specified by `Language` in `[CX]` of WebView2.ini (see Chapter 2 of each component's Usage document) | Chapter 2 of each Usage document |

---
TCedit, TCgrid, TCeditGrid, TCgDBLink and TCsheet appear in the palette [cx/grid]. TCsheetBook, TCsheetToolbar, TCsFormulaBar, TCsSheetTabs, TCsStatusBar and TCsDBLink appear in the palette [cx/ext]. All other components appear in the palette [CX].

![Component palette (CX)](demo/Lazarus/20261028-122432-コンポーネントパレット.jpg)

![Component palette (EXT)](demo/Lazarus/20261208-071245-extパレット.jpg)

![Component palette (Grid)](demo/Lazarus/20261208-071321-cxgridパレット.jpg)

---
### Samples (grids and spreadsheet)

| Sample | Contents |
|---|---|
| `demo\Lazarus\cxSheet` | An Excel-style spreadsheet app: main menu, toolbar, formula bar, sheet tabs, and status bar. It opens and saves xlsx, ods, CSV and more, with print preview and PDF output |
| `demo\Lazarus\tcSheet` | A small spreadsheet made by just placing components (TCsheetBook and two sheets) |
| `demo\Lazarus\tcSheetDB` | Shows a database table in TCsheet and edits it (TCsDBLink) |
| `demo\Lazarus\tcSheetHeadless` | A program without a screen that builds a sheet, calculates, and writes xlsx and others (`cxsheetcore` only) |
| `demo\Lazarus\tcEditGrid` | An address book: load, new entry, search, modify, delete, and store (TCeditGrid) |
| `demo\Lazarus\tcEditGridDB` | Shows a database table in TCeditGrid and edits it (TCgDBLink) |

### Requirements

| Item | Details |
|---|---|
| Lazarus | 5.0 or later (4.8 and earlier are not supported) |
| FPC | 3.2.2 |
| OS | Windows 11 (64-bit) |

### Folders

| Folder | Contents |
|---|---|
| `packages` | Packages (`.lpk`). See the "Packages" table below |
| `source` | Component source code (runtime). Grids and the spreadsheet are split into the subfolders `grid` (TCedit, TCgrid, TCeditGrid, TCgDBLink), `sheet` (the TCsheet screen and parts, TCsDBLink), `sheetcore` (formulas, the data layer, file reading and writing; no screen), and `print` / `printcore` (print preview and PDF) |
| `source\design` | Design-time source (palette registration and component editors) |
| `source\res` | Palette icons (.lrs) |
| `docs` | Usage documents (`*_Usage.md`) for each component. English versions are in `docs\en` |
| `runtime` | Files the WebView2 components use at runtime (`monaco` and `preview`) |
| `demo` | Sample apps for each component (`demo\Lazarus`). For the grid and spreadsheet samples, see the "Samples" table above |

### Packages

| Package | Contents | When needed |
|---|---|---|
| `cx` | Runtime. All components of Chapters 2 to 8: Explorer, editors, browser, layout, and so on | When using the components of Chapters 2 to 8. The grids and spreadsheet (`cxgrid`) depend on it too |
| `cxdsgn` | Design time. Palette [CX] registration, icons, and component editors (used only in the IDE) | When placing the components of Chapters 2 to 8 in the IDE |
| `cxsheetcore` | The core of the spreadsheet: formulas, the data layer, and file reading and writing. Does not use the LCL | When using the spreadsheet. A program without a screen needs only this |
| `cxgrid` | Runtime. TCedit, TCgrid, TCeditGrid, TCgDBLink, TCsheet with its parts, and TCsDBLink | When using the components of Chapter 9 |
| `cxgriddsgn` | Design time. Registration in the palettes [cx/grid] and [cx/ext], icons, and the TCedit settings window (used only in the IDE) | When placing the components of Chapter 9 in the IDE |
| `cxsheetprintcore`, `cxsheetprint` | Print layout and PDF of TCsheet (no screen), and the print preview and print settings windows | When using TCsheet print preview and PDF (optional) |
| `cxsheetshapecore`, `cxsheetshape`, `cxsheetchartcore`, `cxsheetchart` | Shapes and charts of TCsheet | **Under development** (not in the Usage document.) Check that it works before using it |

### Installation

1. First, install the following packages into Lazarus.
   - The Lazarus package for WebView4Delphi (https://github.com/salvadordf/WebView4Delphi)
   - SynEdit is already included with Lazarus
2. Open `packages\cx.lpk` and "Compile" it.
3. Open `packages\cxdsgn.lpk` and "Install" it (the IDE will be rebuilt).
4. After restarting, the components appear in the palette [CX].
5. To use the grids and spreadsheet (Chapter 9) as well, next open `packages\cxsheetcore.lpk` and `packages\cxgrid.lpk` and "Compile" each, then "Install" `packages\cxgriddsgn.lpk` (the IDE will be rebuilt). After restarting, the components appear in the palettes [cx/grid] and [cx/ext]. `cxgrid` uses `cx`, so do 2 and 3 first.
6. To use print preview and PDF, open `packages\cxsheetprintcore.lpk` and `packages\cxsheetprint.lpk` and "Compile" them.

### Using in an application

- When you place a component on a form, `cx` (`cxgrid` for the grids and spreadsheet) is automatically added to the project's required packages (`cxdsgn` and `cxgriddsgn` are not needed in the application).
- An application that uses only the grids and spreadsheet (`cxgrid`) needs neither `WebView2.ini` nor `WebView2Loader.dll`. A program without a screen that uses only the spreadsheet needs just `cxsheetcore` (Chapter 10 of the [TCsheet Usage document](docs/en/TCsheet_Usage.md)).
- PDF output of TCsheet needs a font file for the PDF. The default is `fonts\BIZUDGothic-Regular.ttf` in the application's folder, together with the license text `OFL.txt` (see `demo\Lazarus\cxSheet\fonts`; for details see 9.8 of the [TCsheet Usage document](docs/en/TCsheet_Usage.md)).
- Nothing needs to be written in the .lpr.

Applications that use TCTabBrowser, TCMonacoEditor, TCBookmark, TCPreview, or TCcmd need the following files in the same folder as the EXE.

| File | Contents |
|---|---|
| `WebView2.ini` | Always required. The key values may be empty (if empty, the default location in the EXE's folder is used) |
| `WebView2Loader.dll` | 64-bit version. Obtain it from the WebView4Delphi repository |
| `monaco\` | The TCMonacoEditor editor (only for TCMonacoEditor; `runtime\monaco`. `vs` is `min\vs` from the npm `monaco-editor` package) |
| `preview\` | The preview for TCMonacoEditor and TCPreview (`runtime\preview`) |
| `terminal\` | The screen of TCcmd (`runtime\terminal`) |

```ini
[WebView2]
LoaderDllPath=
UserDataFolder=
MonacoFolder=
PreviewFolder=
TerminalFolder=

[CX]
Language=
```

| Key | Contents | When empty |
|---|---|---|
| `LoaderDllPath` | File path of WebView2Loader.dll | WebView2Loader.dll in the EXE's folder |
| `UserDataFolder` | WebView2 user data folder | EXE's folder\WebView2Data |
| `MonacoFolder` | Folder containing `editor.html` and `vs` | EXE's folder\monaco |
| `PreviewFolder` | Folder containing `preview.html` and `lib` | EXE's folder\preview |
| `TerminalFolder` | Folder containing `terminal.html` and `lib` (TCcmd) | EXE's folder\terminal |
| `Language` (`[CX]`) | Display language `ja` or `en` | Windows display language (`ja` if Japanese, otherwise `en`) |

- A `%name%` written in a value is replaced by a key of the same `[WebView2]` section, or else by a Windows environment variable. For example, write `CXROOT=C:\CX\runtime` and then `TerminalFolder=%CXROOT%\terminal`. A name that is not found is left as it is.
- Relative paths are counted from the EXE's folder. Multiple applications can share one `monaco` and `preview` folder (see the [TCMonacoEditor Usage document](docs/en/TCMonacoEditor_Usage.md)).
- Running requires the Microsoft Edge WebView2 Runtime (already included in Windows 11).
- If you use only TCsEditor, the runtime files are not needed. Place them only when using TCPreview.

#### When using TCaiClient

TCaiClient does not use WebView2 (`WebView2Loader.dll`, `monaco\`, and so on are not needed). Write a section for each AI in `WebView2.ini` in the same folder as the EXE. Communication uses Windows WinHTTP, so no DLL is needed.

```ini
[CaiClient]
TimeoutSeconds=120
RetryCount=2
RetryWaitSeconds=3
LogFolder=

[CaiGemini]
Url=https://generativelanguage.googleapis.com/v1beta/models/%Model%:generateContent
Model=gemini-3.8-flash
ApiKeyEnv=GEMINI_API_KEY
```

- **Do not write the API key in the ini** (because `WebView2.ini` is uploaded to GitHub). Put the key in the environment variable whose name is written in `ApiKeyEnv`. If the environment variable does not exist, the result is a `ceSettings` error and nothing is sent.
- How to set the key and an explanation of every key are in Chapter 3 of the [TCaiClient User Manual](docs/en/TCaiClient_Usage.md).

#### Display language (Japanese / English)

All on-screen text of every component (menus, buttons, messages) is shown in Japanese or English. The language is set by `Language` in `[CX]` of `WebView2.ini` in the same folder as the EXE (`ja` or `en`). If not specified, it follows the Windows display language.

```ini
[CX]
Language=en
```

- Even for applications that do not use WebView2, place `WebView2.ini` when specifying the language (only `[CX]` needs to be written).
- It is read only once, when text is first displayed after startup. For details, see Chapter 2 of each component's Usage document.

### License

MIT License ([LICENSE](LICENSE)). The licenses of external libraries are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

### Support

All components in this repository are free (MIT License), including commercial use. The author offers the following paid services for engineers, companies, and organizations.

1. **Individual support and customization** — adding or changing features to fit your application, and help with introducing the components.
2. **Support and individual maintenance** — answering questions, fixing problems, and keeping your application working with new versions of Lazarus and Windows.

We are looking for sponsors, companies, and organizations who can support this project.

For inquiries and consultations, please send an email to shanqing083@gmail.com.

> ⚡ **Built in 1 minute! Zero lines of code (no-code) gives your app professional-quality modern UI as standard**  
> Just place it on a form and connect the properties. Tear-off tabs, Drag & Drop, full Windows Explorer features, Markdown/Mermaid preview, and more work **without writing a single line of Pascal code**.

---

### 🚀 Why CX Components? (A RAD revolution)

In traditional Lazarus development, to implement Explorer-equivalent file operations, VS Code-style tab tear-off, Markdown preview, and so on, you had to **laboriously write thousands of lines of complex code and Shell API calls**.

**CX Components** fully embeds all the core processing, event handlers, and standard actions inside the components. As a result, you can build professional-grade modern applications immediately with **fully no-code development: just place them and connect the properties**.

#### 📊 Development efficiency comparison (Before / After)

| Feature / Behavior | Traditional Lazarus development | CX Components (no-code) |
| :--- | :--- | :--- |
| **Explorer-equivalent file operations** | Shell API calls, D&D, and move/copy processing written by hand over thousands of lines | **0 lines of code** (just place `TCTreeView` / `TCListView`) |
| **Address bar and search box** | Breadcrumbs, folder lists, path input, history, a threaded search, and showing the results written by hand | **0 lines of code** (just place `TCAddressBar` / `TCSearchBox` and choose the list and tree) |
| **Tab tear-off / docking (Tear-off / Tear-on)** | Form creation, event handlers, and docking logic written by hand | **0 lines of code** (standard behavior with `TCsEditor` / `TCMonacoEditor`) |
| **Editor with syntax highlighting for 26 languages** | Individual SynEdit settings and encoding detection code | **0 lines of code** (just place `TCSynEdit` / `TCsEditor`) |
| **Markdown & Mermaid diagram preview** | Embedding an external rendering engine and writing scroll-sync code | **0 lines of code** (just place `TCPreview`) |
| **WebView2-based tabbed browser** | WebView calls, source retrieval, and PDF output processing implemented by hand | **0 lines of code** (just place `TCTabBrowser`) |
| **Title-bar-integrated tabs & sidebar** | Complex custom drawing of the non-client area of the window | **0 lines of code** (just place `TCTitleBar` + `TCSideBar`) |
| **Status bar for editors** | Writing the caret, mode, encoding and selection into panels from each editor's events by hand | **0 lines of code** (just place `TCStatusBar` and choose the editor) |
| **Command Prompt** | Fully emulating cmd.exe with hand-written drawing | **0 lines of code** (just place `TCcmd`) |
| **Input fields with data types and formats, and an editable grid** | Writing input restrictions, formats, per-cell input parts, and row register / modify / delete by hand | **0 lines of code** (place `TCedit` / `TCeditGrid` and decide the columns) |
| **An Excel-like spreadsheet (formulas, xlsx)** | Driving Excel through OLE (unstable, and Excel is required), or writing formulas, formatting, and file reading and writing by hand | **0 lines of code** (just place `TCsheetBook`; Excel is not needed) |

---

## Chapter 2: File operations and search

The same operations as Explorer, just by placing components on a form.

### `TCTreeView` / `TCListView`
* **Looks and behaves exactly like Windows Explorer!**
* **Fully built-in processing** for copy, move, delete, create new, rename, and so on.
* Full support for the Explorer left pane (navigation window) and right-click context menu (such as "New" and "Send to").
* Standard support for **Drag & Drop** from the desktop or other applications, shortcut creation, and file associations.
* Fully follows the Windows theme (dark mode / light mode).
* ⚡ **No-code effect**: Just place it on a form, and a full-featured Explorer becomes a standard feature of your app.

### `TCAddressBar`
* The same **breadcrumbs** as the Explorer address bar (click a name to go there; click the ">" to list the folders below it). When the width is not enough, the first parts are folded into "...".
* Click to **type a path directly** (Ctrl+L, Alt+D, F4). Paths with `"`, environment variables (`%USERPROFILE%`), and `/` separators are accepted.
* **Back, forward, up, and refresh**, and the "v" on the right shows a list of **recent locations** (history). Supports Alt+Left, Alt+Right, Alt+Up, and F5.
* It works just by choosing `TCListView` and/or `TCTreeView`, and it follows automatically when the list or the tree moves to another folder.
* ⚡ **No-code effect**: Place it, choose the list and the tree, and you get the same address bar as Explorer.

### `TCSearchBox` / `TCFindFile`
* Works like the Explorer search box. **Press Enter to search a folder by name** (it does not search on every keystroke).
* Search methods: **contains, wildcard (`*.pas;*.lfm`), and regular expression**. Case sensitivity, subfolders, and hidden files can be switched from the magnifier menu.
* The search runs in a separate thread, so the screen does not freeze. Found items appear little by little in the **search result view** of `TCListView` (name and location are listed). You can open, copy, delete, and so on just as in a normal list.
* The search component `TCFindFile` has no screen of its own and can also be used by itself (`OnFound`, `OnFinished`, `FindAll`).
* ⚡ **No-code effect**: Place it and choose the list, and you get the same search as Explorer.

### `TCGrepFile`
* **Searches by the contents of files (grep search)**. It narrows the target files by name (`*.pas;*.lfm`) and searches line by line by contains or regular expression.
* The character encoding (UTF-8, UTF-16, Shift-JIS) is detected automatically. Binary files and files that are too large are skipped. It searches in a separate thread, so the screen does not freeze.
* Results are in the form "path(line number): text" (a form usable for tag jumping). Receive them with `OnFound` or write them to a file (`OutputMode`). You can also save them afterwards with `SaveResults`.
* Pass one result line to `TagJump` of `TCMonacoEditor` or `TCsEditor`, and it opens that file and jumps to that line.
* ⚡ **No-code effect**: Place it, decide the folder and the text to search for, and you get a grep search.

---

## Chapter 3: Images

Reading, writing, converting and listing images, and capturing the screen.

### `TCImage` / `TCImageList`
* Used just like `TImage` and `TImageList`, and handles **bmp, jpg (jpeg), png, svg, tif (tiff) and ico**.
* `SaveToFile` **converts to the format of the destination extension** and creates the folder if it does not exist (bmp to jpg, etc.; svg is read-only).
* `TCImageList` can add images with `AddFromFile`, `AddFromImage` and `AddFromFolder`. Sizes are fitted keeping the aspect ratio, and transparency is kept.
* Being a subclass of `TImageList`, it can be chosen as it is for `Images` of `TCPageControl`, `TCSideBar`, `TCExpandPanel` and others.
* ⚡ **No-code effect**: Place it and specify a folder, and you get a list of icons.

### `TCCapture`
* **Captures the desktop screen and saves it to a file** (non-visual). Saves as bmp, jpg, png, tif and ico.
* The range is **the whole desktop (several monitors are supported), the active window, or any rectangle (x, y, x1, y1)**.
* `SaveToFile` creates the folder if it does not exist and converts to the format of the extension. `LoadFromFile` can also read an image.
* It can also include the mouse cursor, wait before capturing (`Delay`), and set the jpg quality.

---

## Chapter 4: Editors, file tree, and bookmarks

Editors based on SynEdit and Monaco Editor, a folder tree, bookmarks, and preview. Just connect them, and an editor environment with file management is complete.

### `TCSynEdit`
* Just place it on a form, and **New / Save As / overwrite-save check / search and replace** are immediately available.
* Automatically detects the file extension and supports **syntax highlighting for 26 programming languages and file formats**.
* **Standard Markdown support**, with automatic detection of character encoding and BOM.
* Zoom in and out, change-location display, Undo/Redo, code folding, and word wrap.
* Full support for Drag & Drop from Windows Explorer and the Windows theme.
* ⚡ **No-code effect**: A professional standalone code editor is complete without writing a single line of code.

### `TCsEditor`
* A **multi-tab editor** with all the features of `TCSynEdit`.
* **Tear-off (detaching tabs) / Tear-on (docking)** achieved with 0 lines of code.
* Real-time preview linked with `TCPreview`.
* Dynamic switching between single-editor and tab-editor modes, tab drag-and-drop reordering, closing, and adding custom popup menu items.
* **Full compatibility** of events and properties with `TCMonacoEditor` (you can switch the editor engine just by swapping the component).
* ⚡ **No-code effect**: Place it and a tab-based multi-window editor becomes a standard feature of your app.

### `TCMonacoEditor`
* Embeds **Monaco Editor**, the core of VS Code, into Lazarus applications.
* Supports minimap display, Markdown preview, and **PDF printing** from the preview.
* Single/tab switching, **Tear-off / Tear-on**, New / Open / Save All files at once, and automatic encoding detection.
* Supports line-based word editing and splitting, search and replace, Undo/Redo, clipboard operations, and **launching the command palette with the F1 key**.
* Full support for Drag & Drop from Windows Explorer and the Windows theme.
* ⚡ **No-code effect**: With 0 lines of code, you can reproduce a genuine VS Code development environment inside your app.

### `TCFileTree`
* Shows **folders and files in a single tree** rooted at a specified folder (usable like the VS Code Explorer; `TCListView` is not needed).
* Operations, drag and drop, the right-click menu, and the open action all work without writing code.
* Just connect it to `TCMonacoEditor`, `TCsEditor`, or `TCTabBrowser`, and you can open files by double-clicking or from the right-click menu.
* ⚡ **No-code effect**: Place it and connect an editor, and an editor with a file list is complete.

### `TCBookmark`
* **Bookmark management like Firefox's**. There are two kinds of bookmarks, URL links and links to files on the local PC, plus folders and separators.
* A URL opens in `TCTabBrowser`, and a file opens in `TCMonacoEditor` (left click, right-click menu, Enter).
* You can add, edit, delete, cut, copy, paste, and move by dragging, and search by name, URL, and file path.
* Files, folders, .url files, and shortcuts from Explorer, and URLs from a browser, can be dropped to register them.
* Import and export work with Chrome, Edge, Firefox, and HTML files.
* It saves automatically after every operation, and on the next start shows everything as it was, including which folders are open.
* ⚡ **No-code effect**: Place it and connect where to open, and bookmark management is added.

### `TCPreview`
* A high-performance preview engine with full support for **Markdown and Mermaid diagrams**.
* **Supported Mermaid diagrams (11 types)**: flowcharts (top-down / left-right), sequence diagrams, use case diagrams, class diagrams, ER diagrams, Git graphs, user journeys, XY charts (bar and line), quadrant charts, and architecture diagrams.
* Zoom in and out, synchronized scrolling and scroll-width adjustment, and ON/OFF control for loading external URL images.
* Supports **PDF printing and output**. Full support for the Windows theme.
* ⚡ **No-code effect**: Interactive preview of documents and diagrams with 0 lines of code.

### `TCStatusBar`
* **Just choose the editor** (`Editor`) and the status bar shows insert / overwrite, line and column, character encoding, selected characters with total lines, and language. `TCMonacoEditor`, `TCSynEdit` and `TCsEditor` are supported, and switching the editor is a single assignment.
* It does not take over your own events such as `OnCursorChange`; the editors only gain a notification that the bar registers with.
* Choose `ListView`, `FileTree` or `SearchBox` as well, and the message panel shows the item count or selected count, the selected path, or the search count ("Searching... 128 found").
* Panel numbers are set with `ModePanel`, `PositionPanel` and so on (`-1` hides an item), and the text follows the CXLang language (Japanese / English).
* ⚡ **No-code effect**: Place it and choose the editor, and the status bar is complete.

### Combining `TCsEditor` / `TCMonacoEditor`
* **Combined with `TCFileTree`**, a tabbed text editor with file editing is complete with no code.
* **Combined with `TCBookmark`**, you get binder-style file management, plus editing, preview, and printing (PDF output). `TCBookmark` works as a collection of links to the original files, so you do not have to worry about where the originals are. Text, HTML, and Markdown files can all be managed, sorted into folders by group.
* Folding, word wrap, and line-number ON/OFF are built in, and so are highlighting and `TagJump`.
* ⚡ **No-code effect**: Just place the components and connect them, and an editor environment with file management is complete.

---

## Chapter 5: Browser

A tabbed web browser using WebView2.

### `TCTabBrowser`
* A **modern tabbed browser** based on WebView2.
* Retrieves the HTML source of the displayed page, and supports saving and loading files.
* Drag-and-drop reordering and closing of tabs, and custom right-click popup menus.
* Built-in **screen capture saving** and **save as PDF** features.
* Injects and runs external JavaScript, and supports page switching when a task completes.
* Full support for the Windows theme.
* Page display supports **both asynchronous and synchronous modes**, so you can run the next step as soon as a given page has finished displaying.
* You can also get the HTML code of the displayed page, and specify the `UserAgent`.
* After a page is displayed, you can **run JavaScript** on it, which makes analysis of web pages possible. The browser's debugging tools (DevTools) can be opened too.
* You can build web page analysis, editing, and display features into your own app.
* **`SingleTab`** (default `True`): works as a single-page web browser (the tab strip is hidden, and requests for a new window open in the same tab). Set it to `False` and it works as a tabbed browser.
* ⚡ **No-code effect**: Integrate a full-featured web browser into your app with 0 lines of code.

---

## Chapter 6: AI and command execution

A command prompt, and a component that calls an AI API.

### `TCcmd`
* A **command prompt inside a form**. Emulates cmd.exe, PowerShell, ssh, vi, python, and so on (colors, cursor, full-width characters, selection, search).
* Redirection (`>`, `2>&1`) and pipes (`|`) work as in cmd.exe. No console window appears.
* Saves an output log and a command history to files. `RunCapture` returns standard output, standard error, and the exit code of a command separately.
* Font, colors, light/dark theme, cursor, and number of lines kept can be set in the Object Inspector.
* **Run commands** inside your own app. You can **specify the shell**, so sh, bash, csh, PowerShell, and others can be used.
* Connect to a server over ssh, edit files there, or generate a script on the fly and run it.
* Combined with `TCsEditor` / `TCMonacoEditor`, features such as code editing plus git operations in the console, or running Python on the spot, can be built into your own app in just a few lines.
* ⚡ **No-code effect**: Just place it, and your app has a working command prompt.

### `TCaiClient`
* A component that **calls an AI API** (non-visual). It sends text and attached files (text, CSV, PDF, images) and receives the answer as a string.
* Only two methods: `AskAndWaitText` (plain prose without Markdown syntax) and `AskAndWaitMD` (Markdown). They **return when the answer arrives**, so you can write `S := CaiClient1.AskAndWaitMD(Memo1.Text);`. The screen does not freeze while waiting, and `Cancel` can stop it.
* Congestion (HTTP 503), rate limiting (429), and communication failures are **retried automatically**. The wait time and the number of retries are specified in `WebView2.ini`.
* The API key is not written in `WebView2.ini`; it is kept in an **environment variable** (`ApiKeyEnv`). Communication uses Windows WinHTTP, so no DLL is needed.
* Combined with `TCMonacoEditor`, you can send the text of the editor to an AI and put the answer back into the editor.
* Five AIs are supported: Gemini, Ollama (local LLM; no API key and no payment needed), ChatGPT, Meta, and Claude. Connection to ChatGPT, Meta, and Claude has been confirmed through Ollama's compatible entrance.
* ⚡ **No-code effect**: Place it and write the URL, model, and environment variable name in the ini, and asking an AI takes one line.

---

## Chapter 7: Layout and splitting

Components for building the screen: sidebars, expandable panels, splitters, group boxes, and more.

### `TCSideBar`
* Instantly builds a **navigation sidebar** in VS Code style.
* Standard support for everything a sidebar needs, including show/hide toggling and variable width.
* Full support for the Windows theme.
* ⚡ **No-code effect**: Just place it, and a professional sidebar layout is complete.

### `TCExpandPanel`
* A **panel that expands and collapses like an accordion**.
* **Resize panels by dragging the boundary between them** (at run time and at design time). The last open panel fills the remaining space automatically.
* Full support for the Windows theme.

### `TCSplitter`
* A splitter used like the standard `TSplitter`, but it **shows a blue line on hover and while dragging**. The line color (`HighlightColor`) and the cursor (`SplitCursor`) can be set, and `OnMouseEnter` / `OnMouseLeave` are available.

### `TCPairSplitter`
* Used like the standard `TPairSplitter`: two sides (`Side1`, `Side2`) with a splitter between them.
* **Each side can be hidden or shown** (`Side1.Visible := False` / `Show` / `Hide`). Hiding one side makes the other fill the whole area, and showing it restores both. Both cannot be hidden (use the `Visible` of the `TCPairSplitter` instead).
* **A blue line appears on mouse over and while dragging**, like `TCSplitter`. The line color (`HighlightColor`) can be set at design time, and the splitter can be dragged in the form designer.
* ⚡ **No-code effect**: Place it, and a show/hide-able two-pane layout is complete.

### `TCCheckListBox`
* Supports single-line and multi-line selection. Full support for the Windows theme.

### `TCGroupBox`
* An improved, higher-quality version of the standard `TGroupBox` that fixes drawing problems. Full support for the Windows theme.

### `TCCheckGroupBox`
* A GroupBox and CheckBox combined. **Automatically enables or disables child controls based on the check state with 0 lines of code**.
* Full support for the Windows theme.

---

## Chapter 8: Tabs and extended controls

Components that make browser-style tabs. Use `TCPageControl` when you place components on each page, and `TCTabBar` when you only want tab management and will switch the screen yourself.

### `TCTitleBar` + `TCPageControl`
* **Places tabs directly on the window's title bar**.
* Popup menus, icons, and speed buttons can be placed directly inside the title bar.
* Supports moving and deleting tabs, changing titles, and scrolling display.
* Full support for the Windows theme.
* Used with pages that hold components (switching is done by the component). **By default, tabs cannot be closed** (so that pages built at design time are not destroyed at runtime). Add [×] and [＋] with `Options` (`nboShowCloseButtons`, `nboShowAddTabButton`). The [×] in the [∨] tab list and the right-click "Close tab" follow it as well.
* No third-party tab component is used; the drawing is CX's own, and it follows the system colors.
* ⚡ **No-code effect**: A title-bar-integrated tab UI like Chrome or Edge is achieved with 0 lines of code.

### `TCTabBar`
* A component with **only a tab strip and no pages** (a subclass of `TCPageControl`). Use it when the **application switches the screen itself**, as in the tabs of an editor.
* It handles tab operations such as new ([＋]), close ([×], middle button), reorder (drag), and rename (right-click). Creating the page contents, switching their display, and destroying them are written by the application.
* Notifications come through `OnTabClick`, `OnTabPlusClick`, `OnTabMouseUp`, `OnTabDragOut` (a tab was dragged and released outside the strip), `OnPageClose`, and `OnPageMoved`. Detaching and joining tabs is done by the application.
* It is used for the tabs of `TCsEditor` and `TCMonacoEditor`.
* ⚡ **No-code effect**: Just place it, and a browser-style tab strip is added.

---

## Chapter 9: Input, grids, and spreadsheet

Input fields, grids, and a spreadsheet that works like an Excel sheet. They are in the packages `cxgrid` (runtime) and `cxgriddsgn` (design time), and appear in the palettes [cx/grid] and [cx/ext] (for installation, see step 5 of "Installation" above). Neither Excel nor any DLL to drive Excel is needed.

### `TCedit`
* An input field where you can specify the **data type (string, integer, decimal, currency, percentage, date, time, date-time, boolean), the format, and input restrictions**. Read and write the value with `Value` (do not use `Text`).
* Without focus it shows the text arranged by the format (`¥1,234`). With focus it shows an easy-to-edit form (`1234`). Enter or leaving the field confirms; Esc cancels.
* ⚡ **No-code effect**: Just decide `DataType` and `Format`, and you get an input field that checks numbers and dates.

### `TCgrid` / `TCeditGrid`
* **`TCgrid`**: a grid for "viewing" data. It can **load** CSV and others, **sort**, **filter**, **search and replace**, copy, and save. The number of rows is limited only by memory (about 1 million rows is usable).
* **`TCeditGrid`**: `TCgrid` plus **row editing (new entry, modify, delete, paste)**. You can choose an input part for each cell: input field, drop-down, radio, check, and so on.
* In both, Part 1 of the user manual builds an address-book sample (`demo\Lazarus\tcEditGrid`) step by step so that you learn by making it.
* ⚡ **No-code effect**: Decide the columns and place it, and you get an input screen that can load, search, register, modify, and delete.

### `TCgDBLink`
* A component (no screen) that **connects a database table (`TDataSet`) to `TCeditGrid` / `TCgrid`**. It shows the table, and writes the data the user changed back to the database.
* Anything that is a `TDataSet` can be connected, such as `TSQLQuery` and `TBufDataset` (sample: `demo\Lazarus\tcEditGridDB`).
* ⚡ **No-code effect**: Place it and choose the table and the dataset, and you get a database input screen.

### `TCsheet` / `TCsheetBook` and others

**Supported functions** 

- Aggregate and math (77)
- Statistics (79)
- Conditional aggregation (8)
- Logic and branching (13)
- Information (21)
- Text (42)
- Date and time (25)
- Lookup and reference (15)
- Dynamic arrays (17)
- Financial (24)
- Database (12)
- Engineering (19)
- LAMBDA (7)
- Random numbers (3)

* A **spreadsheet that works like an Excel sheet**. You type values and formulas into cells, and formatting (number format, font, color, borders, alignment), conditional formatting, sorting, find and replace, copy and paste, fill, undo / redo, and multiple sheets work with the same operations as Excel.
* **Formulas: 362 functions.** Results are made to be the same as Excel's, and arrays, spilling, defined names, and the automatic fixing of addresses (when rows or columns are inserted or deleted) are supported.
* **Files: xlsx (Excel), ods (LibreOffice), xls (Excel 97–2003), CSV, HTML, Markdown, and its own format (.cxls)** are read and written.
* **Place just one `TCsheetBook`** and the toolbar (`TCsheetToolbar`), formula bar (`TCsFormulaBar`), sheet tabs (`TCsSheetTabs`), and status bar (`TCsStatusBar`) are added. The parts can also be separated and placed wherever you like. The application can add buttons, menus, and events.
* **From code, you can do what Excel's VBA does** (read and write cells, formatting, sorting, reading and writing files) in Pascal.
* **Programs without a screen** (console, server, batch) can also build a sheet, calculate, and make files (`cxsheetcore` only; sample: `demo\Lazarus\tcSheetHeadless`).
* It can be a **database front end** (`TCsDBLink`; sample: `demo\Lazarus\tcSheetDB`).
* **Print preview and PDF output** are in a separate package (`cxsheetprint`). It does not print directly on paper (make a PDF, and you can print it from any PC).
* Shapes and charts (a separate package) are under development and are not in the user manual.
* No Microsoft Excel code, images, or documents are used. Excel's results serve only as a reference when verifying behavior; TCsheet is an entirely separate product (see "Relationship with Microsoft Excel" in the [TCsheet Usage document](docs/en/TCsheet_Usage.md)).
* A working example is the Excel-style app `demo\Lazarus\cxSheet`.
* ⚡ **No-code effect**: Just place `TCsheetBook`, and an Excel-style sheet is added to your app's screen.

(Below are Sections 2 and 3 of the TCsheet specification. A section number written as a bare number such as "8.6" refers to a section of the [user manual](docs/en/TCsheet_Usage.md).)

#### 2. Feature comparison

As material for choosing TCsheet, this compares the number of functions and the other features with FPSpreadsheet and Excel.

##### 2.1 Number of functions

| | TCsheet | FPSpreadsheet | Excel (as of 2026-12) |
|---|---|---|---|
| Number of functions | **362** | 111 | 524 |
| Of Excel's functions, how many it has | 363 (the comparison table in 5.2 of this document; Excel's DBCS is counted as the same function as JIS) | fewer than 111 | 524 |
| FPSpreadsheet's functions | has all of them | 111 | |
| Same results as Excel? | Checked against Excel 2021 (about 3,100 of the same formulas) | No record of checking against Excel | |
| Dynamic arrays (spilling), `FILTER`, `SORT`, `UNIQUE`, `XLOOKUP` | **Yes** (8.6) | No | Yes |
| `LET`, `LAMBDA` (make your own functions in formulas) | **Yes** | No | Yes |
| The application adds functions in Pascal | Possible (8.10) | Possible | VBA, add-ins |

- **Commonly used functions** (aggregation, conditional aggregation, lookup, text, date, logic) are almost all present.
- Also present: financial functions (payment breakdowns, depreciation, yields for irregular dates), matrices, statistics such as the normal distribution, database functions (`DSUM` and others), and binary / hexadecimal conversion.
- **Missing** are mainly specialist fields: statistical distributions and tests other than the normal distribution (`T.DIST`, `CHISQ.TEST`, and so on), financial bonds (`PRICE` and so on), complex numbers and Bessel functions, unit conversion (`CONVERT`), cube, and web. Which ones are missing is shown in the comparison table in 5.2 of this document.
- The syntax and examples of each function are given in the function reference (not published in this repository).

##### 2.2 Other features

| Feature | TCsheet | FPSpreadsheet |
|---|---|---|
| Screen | An Excel-like screen (toolbar, formula bar, sheet tabs, status bar, right-click menu, format window, insert-function window) is added just by placing components | A component that shows a table (grid) and a button component. The application builds the screen |
| Undo / redo | Everything can be undone, including changes made from code (6.5) | None |
| Recalculation | Only the formulas that depend on the changed cells are recalculated. Aggregates over the same range are reused | Everything is recalculated |
| Japanese | Screen, messages, IME (the text being converted appears inside the cell), Shift_JIS CSV | IME partly |
| Without a screen | The same data layer as the screen can be used in a program without a form (Chapter 10) | Possible |
| File formats | xlsx, xls, ods, CSV, HTML, Markdown, Wiki, and its own format .cxls (1.2) | About as many |
| Database | TCsDBLink, a component that connects to a `TDataSet` (Chapter 11) | — |
| Charts and printing | None (1.3) | Charts are mainly for writing out. Print settings are read and written (it does not print) |

#### 3. Speed comparison

##### 3.1 What was measured, and why

This was measured to answer with numbers the question: "Is TCsheet practical for large tables? How does it compare with FPSpreadsheet and Excel?" It is material for choosing. The numbers are **reference values** for the PC and data used when measuring.

##### 3.2 Conclusion

| What you want to know | Answer |
|---|---|
| Is it usable with 1 million rows? | **Yes.** Entering 1 million rows and 1 million formulas takes about 6 seconds. After that, changing one cell recalculates in an instant (under 16 ms) |
| Is it usable with 10 million rows? | **Yes, without a screen** (10.5). Loading takes about 2 min 40 s, searching 1.7 s, sorting 55 s, saving CSV 18 s, and entering 10 million formulas 50 s. The on-screen TCsheet is limited to 1,048,576 rows |
| Compared with FPSpreadsheet | **TCsheet is faster in most operations.** The difference is especially large for recalculating formulas and for aggregates (200 SUM and COUNT over 1 million rows: TCsheet 0.03 s, FPSpreadsheet 283 s). It loses only in inserting at row 1 (TCsheet 3.5 s, FPSpreadsheet 1.1 s), saving xlsx, and replacing in 10 million rows |
| Is scrolling smooth? | **Yes.** Redrawing for one wheel notch takes 16–23 ms on a screen full of cells, and 30–45 ms even at a full-HD size (3.6 of this document) |
| Compared with Excel | **Entering formulas, aggregating, and recalculating after changing one cell are about the same, or TCsheet is faster.** **Inserting rows, sorting, copying down, and formulas that look up a table (INDEX / MATCH, COUNTIF) are faster in Excel** (inserting at row 1 of 1 million rows: TCsheet 3.5 s, Excel 0.24 s) |

**What to do**
- For a screen that works with tables of up to 1 million rows the way Excel does, TCsheet is usable.
- Avoid repeatedly inserting rows at the top of a large table; it is slow.
- To calculate tables of more than 1 million rows with formulas, use TCsheet without a screen. If you only want to look at the values, use TCgrid (see the CXGrids manual).

##### 3.3 Comparison with 1 million rows (with screen, without screen, FPSpreadsheet, Excel)

Times are in milliseconds (ms). Smaller is faster, and **bold** is the shortest (fastest) in the row. "Under 16" means it was shorter than the measurable resolution (about 16 ms). A "—" in the table means that product was not measured for that item.

| Operation (ms) | Screen (TCsheet) | Without screen (data layer) | FPSpreadsheet | Excel |
|---|---|---|---|---|
| Enter 1 million rows (numbers and formulas) | 6,750 | **6,063** | 7,110 | 10,975 |
| Insert at row 1 | 3,641 | 3,469 | 1,141 | **237** |
| Sort 1 million rows (descending) | 3,515 | 3,406 | 4,594 | **1,398** |
| Copy down 1 million rows | 2,438 | 2,391 | 5,875 | **1,335** |
| Change A1 in a sheet of 1 million formulas | **under 16** | **under 16** | 3,140 | 30 |
| 200 SUM and COUNT (over 1 million rows) | **31** | **31** | 283,062 | 388 |
| 100 SUM in a table of 1 million cells | **under 16** | **under 16** | 2,469 | 344 |
| Then change A1 | **under 16** | 15 | 2,266 | 9 |
| 1 million formulas mixing functions | 11,672 | **11,297** | 134,672 | 13,912 |
| 1,000 INDEX / MATCH | 266 | 250 | 162,734 | **92** |
| 100 COUNTIF | 1,421 | 1,407 | 70,500 | **639** |
| Save xlsx | 10,156 | 9,734 | **6,984** | — |
| Load xlsx (including calculation) | 10,578 | **10,328** | 15,234 | — |
| Load its own format (.cxls) | 6,125 | **6,109** | — | — |

##### 3.4 10 million rows: load a CSV, then search, sort, save, and calculate with formulas

These are the times when TCsheet without a screen (the data layer; the row limit is removed, 10.5) and FPSpreadsheet read the same CSV (3.5) and did the following work. Times are in ms, memory in MB, and **bold** is the shortest / smallest in the row.

**What the work was**:
- Load: read the whole CSV.
- Search: count the cells containing "Tx99999" among all cells (case-sensitive).
- Replace: replace that text with "Tz99999".
- Sort: by ID (column A), ascending.
- Insert and delete rows and columns: insert one row at row 2 and delete it; insert one column before column A and delete it.
- Move: move column J (all rows) to column L.
- Save: write to CSV.
- Enter formulas: enter `=C*D` (quantity × amount) in column K from row 2 down for all rows, and the total `=SUM(K2:K…)` in M1 (including calculation).
- Recalculate: recalculate all formulas. Change one: change C2 and recalculate.

**10 million rows**

| Operation | TCsheet (no screen) | FPSpreadsheet |
|---|---|---|
| Load | **161,344** | 296,375 |
| Search | **1,657** | 89,922 |
| Replace | 2,843 | **2,375** |
| Sort | **55,235** | 533,250 |
| Insert row | **1,844** | 13,297 |
| Delete row | **1,515** | 18,344 |
| Insert column | **1,641** | 13,031 |
| Delete column | **1,578** | 18,218 |
| Move (one column) | **13,172** | 19,562 |
| Save (CSV) | **18,203** | 108,063 |
| Enter formulas (including calculation) | **49,625** | 154,219 |
| Recalculate (all) | **11,609** | 113,188 |
| Change one and recalculate | **563** | 114,375 |
| Memory (maximum, MB) | **26,997** | 30,704 |

**How to read it**
- **The answers are the same in both** (the number found, the number replaced, the first ID, and the sum of the formulas all match).
- With FPSpreadsheet, the component's replace command did not replace from the second hit onward, so every cell was traversed and rewritten (that time is shown).
- Memory is about 27 GB for 10 million rows (about 31 GB for FPSpreadsheet), roughly 250 bytes per cell. Large tables need a computer with a lot of memory.

##### 3.5 How it was measured

| Item | Contents |
|---|---|
| PC | CPU Ryzen 5 5600X (6 cores, 12 threads), Windows 11 Pro |
| TCsheet | With a screen (`TCsheet`) and without a screen (the data layer; Chapter 10). Lazarus 5.0 RC1, FPC 3.2.2, 64-bit |
| FPSpreadsheet | Another spreadsheet component for Lazarus (the same content written with FPSpreadsheet's commands) |
| Excel | Excel 2021 (16.0, Japanese version), driven through COM from PowerShell. Screen updating off, calculation automatic (Excel's default; it calculates on several threads). Values and formulas are passed in one batch as arrays |
| Runs | One (a single run is already long for 1 million and 10 million rows). The unit is ms (1/1000 s) |
| Check | After measuring, the values of fixed cells (such as `B1000000 = 2000000`) were read, and the four were confirmed to be the same |

**Data measured**:

- Table 3.3: column A is numbers (1 to 1,000,000), and column B is the formulas `=A1*2` to `=A1000000*2`.
- Table 3.4: a 10-column CSV (ID, name, quantity, amount, date, memo, and so on) of 10 million rows (955 MB), made with `test\TCsData\gen_big.exe`. The same CSV was read by both.

**Operations measured** (3.3):

| Item | Operation measured |
|---|---|
| Enter 1 million rows (numbers and formulas) | Enter the original table (1 million numbers and 1 million formulas) into an empty sheet, until the calculation finishes |
| Insert at row 1 | Insert one row before row 1 of the original table (all 1 million formula addresses shift) |
| Sort 1 million rows (descending) | Sort A1:B1000000 by column A, largest first (the formulas move together) |
| Copy down 1 million rows | Copy the formula in B1 down to B1:B1000000 (the same as Ctrl+D) |
| Change A1 in a sheet of 1 million formulas | Set A1 of the original table to 7 (only B1 is recalculated) |
| 200 SUM and COUNT (over 1 million rows) | Enter 200 of `=SUM(A1:A1000000)+COUNT(B1:B1000000)` in D1:D200 of the original table (**200 aggregates over the same range**) |
| 100 SUM in a table of 1 million cells | Enter 100 of `=SUM(A1:A50000)` in a numeric table of 50,000 rows × 20 columns (1 million cells) |
| Then change A1 | Set A1 of that table to 7 (the 100 SUM are recalculated) |
| 1 million formulas mixing functions | Enter 1 million of `=IF(MOD(A1,3)=0,ROUND(SQRT(A1),2),LEN(CONCATENATE("x",A1)))` in column C of the original table |
| 1,000 INDEX / MATCH | Enter 1,000 of the form `=INDEX(B1:B1000000,MATCH(97,A1:A1000000,0))` (the number searched for is a multiple of 97) in column D of the original table |
| 100 COUNTIF | Enter 100 of the form `=COUNTIF(A1:A1000000,">"&1000)` (from 1,000) in column E of the original table |
| Save and load xlsx | Save the original table to xlsx, and load that xlsx (loading includes the calculation after reading) |
| Load its own format (.cxls) | Save the original table in its own format (.cxls) and load it (only the loading is measured) |

##### 3.6 Scrolling speed (redrawing the screen)

**What was measured**: Turning the wheel one notch moves the table 3 rows and redraws the screen. The time this redraw takes decides how smooth scrolling feels. If one redraw takes more than 50 ms, 20 redraws per second are not possible and it looks jerky (the goal of test specification P-01 is 50 ms or less per redraw).

**Conclusion**: In version 4.11 the drawing method was fixed, and it became **3 to 4 times faster**. Before, one redraw of a screen full of cells took 70–85 ms (130–160 ms at a full-HD size); now it takes 16–23 ms (30–45 ms). Every kind of content is below the 50 ms goal.

**Times (median per notch, ms)**

| Content | Before (1280×800) | Now (1280×800) | Before (1920×1050) | Now (1920×1050) |
|---|---|---|---|---|
| Empty sheet | 6.6 | **2.8** | 12.2 | **4.0** |
| Numbers (standard number format) | 75.6 | **21.1** | 151.6 | **40.9** |
| Numbers (`#,##0.00`) | 76.9 | **17.8** | 154.4 | **34.5** |
| Text | 66.9 | **15.7** | 131.9 | **29.6** |
| With formatting (bold every other column, fill every 5 rows, borders on everything) | 81.5 | **22.3** | 162.9 | **44.4** |
| Conditional formatting (3-color scale, bold and color by value, data bars) | 77.2 | **23.1** | 155.8 | **45.0** |
| Long text only in column A (overflows to the right; the rest empty) | 10.0 | **6.3** | 16.9 | **9.0** |

**What was slow and how it was fixed**: 90% of the time was spent in the OS (Windows) drawing calls. Measured one by one, these three took most of it.

| What was slow | Time per call | How it was fixed |
|---|---|---|
| Re-creating the font | about 30 µs | It was re-created for every cell. Now it is not re-created if it is the same as the current font. On screens with mixed formats, cells with the same font are drawn in a row to reduce switching |
| Drawing text with `DrawText` | about 20 µs | Single-line text is positioned by our own calculation and drawn with `ExtTextOut` (about 4 µs). Text with wrapping or line breaks is still drawn with `DrawText` |
| Painting backgrounds and grid lines | about 3 µs × 3 times per cell | For each part of the screen, the background is painted once, and grid lines are drawn as one line per column / row. Only cells with a fill are painted on top |

**Appearance**: The screens before and after were compared pixel by pixel. For the seven kinds of content above they are identical down to the pixel. In sheets packed with all kinds of formatting (merged cells, freeze panes, wrapping, shrink to fit, rotation, rich text, icons, borders, hidden rows and columns, and so on), there is a difference in one place: for pairs of letters such as "To", the spacing may differ by 1 pixel. This is because `DrawText` draws letter pairs closer together (kerning) and `ExtTextOut` does not. The text widths used to decide overflow and alignment were already measured without kerning, so the drawing position and that width now agree. Japanese text and digits were identical down to the pixel.

**How it was measured**

| Item | Contents |
|---|---|
| PC | Same as 3.5 (Ryzen 5 5600X, Windows 11 Pro; Lazarus 5.0 RC1, FPC 3.2.2, 64-bit) |
| Tool | `test\TCsheet\csheet_scroll.exe` (a tool for comparison, not a test). It shows a window, turns the wheel down one notch at a time 100 times (3 rows per notch, 300 rows in all), and measures the time until drawing finishes each time. The table shows the median |
| Data | 2,000 rows × 40 columns. Numbers are `(row×37 + column×101) mod 100000 ÷ 7`, text is `Item` plus the number. Standard font (9 pt) |
| Window size | 1280×800 (about 600 visible cells) and 1920×1050 (about 1,300). The window size is changed with the environment variables `CX_W` and `CX_H` |
| Appearance comparison | The same tool's `shot` writes the drawn screen to an image, and the before and after were compared pixel by pixel |


---
* Screenshots from the demo app

![Component palette](demo/Lazarus/20261028-122432-コンポーネントパレット.jpg)

![TCTreeView_TCListView](demo/Lazarus/20261028-122756-TCTreeView_TCListView.jpg)

![TCsynEdit](demo/Lazarus/20261028-124621-TCsynEdit.jpg)

![tcTabBrowser01](demo/Lazarus/20261028-125612-tcTabBrowser01.jpg)

![tcTabBrowser02](demo/Lazarus/20261028-130138-tcTabBrowser02.jpg)

![tcTabBrowser03](demo/Lazarus/20261028-130217-tcTabBrowser03.jpg)

![tcTabBrowser04](demo/Lazarus/20261028-130419-tcTabBrowser04.jpg)

![tcMonacoEditor](demo/Lazarus/20261028-131941-tcMonacoEditor.jpg)

![tcSideBar](demo/Lazarus/20261029-043741-tcSideBar.jpg)

![tcSideBar02](demo/Lazarus/20261030-045432-tcSideBar02.jpg)

![tcPageControl](demo/Lazarus/20261029-084726-tcPageControl.jpg)

![tcBookmarks](demo/Lazarus/20261028-133312-tcBookmarks.jpg)

![tcExpandPanel](demo/Lazarus/20261105-140515-tcExpandPanel.jpg)

![tcFileTree](demo/Lazarus/20261105-173106-tcFileTree.jpg)

![tcCmd](demo/Lazarus/20261107-221839-tcCmd.jpg)

![tcEditGrid](demo/Lazarus/20261206-225233-tcEditGrid.jpg)

![tcSheet](demo/Lazarus/20261206-225516-tcSheet.jpg)

![tcSheetDB](demo/Lazarus/20261206-225626-tcSheetDB.jpg)

![cxSheetサンプル](demo/Lazarus/20261208-230252-cxSheetサンプル.jpg)

![cxSheetサンプル図](demo/Lazarus/20261210-085856-図.jpg)

![cxSheetサンプルグラフ](demo/Lazarus/20261210-085924-グラフ.jpg)

