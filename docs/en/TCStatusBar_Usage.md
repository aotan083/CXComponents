# TCStatusBar Usage

Author: aotan083
Date: 2026-11-29
Version: 1.0

---

**Class**: `TCStatusBar` (descends from `TStatusBar`) / **Unit**: `uCStatusBar` / **Palette**: `CX`

A status bar that shows the state of an editor, list or search box just by linking it. You do not need to write `OnCursorChange` and similar handlers (those events remain available to your application).

## What it shows

| Panel | Content | Example | Linked component |
|---|---|---|---|
| 0 | Insert / overwrite | `INS` | `Editor` |
| 1 | Line and column | `Ln 12, Col 5` | `Editor` |
| 2 | Character encoding | `UTF-8` | `Editor` |
| 3 | Selected characters / total lines | `Sel 24 chars / 380 lines` | `Editor` |
| 4 | Language | `markdown` | `Editor` |
| 5 | Message | `3 items selected`, `Searching... 128 found` | `ListView`, `FileTree`, `SearchBox` |

The panels needed by a linked component are added automatically. Existing panels keep their width and are not otherwise touched.

## Properties

| Name | Type | Description |
|---|---|---|
| `Editor` | TComponent | One of TCMonacoEditor, TCSynEdit, TCsEditor. Any other component raises `EInvalidOperation` |
| `ListView` | TComponent | A TCListView. Shows item count / selected count in the message panel |
| `FileTree` | TComponent | A TCFileTree. Shows the selected path in the message panel |
| `SearchBox` | TComponent | A TCSearchBox. Shows the search count in the message panel |
| `ModePanel`, `PositionPanel`, `EncodingPanel`, `SelectionPanel`, `LanguagePanel`, `MessagePanel` | Integer | Panel index for each item. Defaults 0, 1, 2, 3, 4, 5. `-1` hides the item |
| `PositionFormat` | string | Format for line and column: `Format(fmt, [line, column])`. Empty uses the default for the current language (`Ln 12, Col 5` / `12 行 : 5 桁`) |
| `Message` | string | Read-only (run time). The text currently in the message panel |

## Methods

| Name | Description |
|---|---|
| `UpdateStatus` | Refreshes the display from the editor's current state |
| `ShowMessage(AText)` | Shows text in the message panel (replaced by the next notification from a component) |

## Events

| Name | Description |
|---|---|
| `OnEditStatus(Sender, const AStatus: TCEditStatus)` | Right after the editor panels are updated |
| `OnMessage(Sender, ASource: TComponent; var AText: string)` | Just before a message is shown. Change `AText` to show something else |

Fields of `TCEditStatus`: `Ready`, `Line`, `Column`, `Overwrite`, `SelLength`, `LineCount`, `Encoding`, `Language`.

## Usage

Put a `TCStatusBar` and an editor on the form, then choose the editor in the Object Inspector's `Editor` property.

Switching in code:

```pascal
CStatusBar1.Editor := CsEditor1;        // switch; the previous editor is detached automatically
CStatusBar1.Editor := nil;              // detach (the editor panels become empty)
```

Showing list and search state in the one message panel:

```pascal
CStatusBar1.ListView := CListView1;
CStatusBar1.SearchBox := CSearchBox1;   // the text from whichever component notified last is shown
```

Changing the message text:

```pascal
procedure TForm1.CStatusBar1Message(Sender: TObject; ASource: TComponent; var AText: string);
begin
  if ASource = CFileTree1 then AText := 'Folder: ' + AText;
end;
```

## Notes

- `UTF-8 BOM` is shown for `Encoding = ceUTF8BOM` in TCMonacoEditor and TCsEditor, and for `EncodingType = feUTF8` with `HasBOM = True` in TCSynEdit.
- Line and column are updated on key and mouse operations and when the screen is repainted. If you only change `CaretX` from code, the update may wait until the next repaint.
- TCMonacoEditor and TCsEditor gained a read-only `Overwrite` property (whether overwrite mode is on). Switching is still done with `ToggleOverwrite`.
- The displayed text follows the CXLang language (Japanese / English).
