# TCStatusBar Design

Author: aotan083
Date: 2026-11-29
Version: 1.0

---

**Environment**: Lazarus 5.0 or later (FPC 3.2.2). Lazarus 4.8 and earlier are not supported. The unit is `uCStatusBar.pas` (LCL only). It is part of the cx package.

## 1. Purpose and policy

- `TCStatusBar` descends from `TStatusBar`. Linking `Editor` to a TCMonacoEditor, TCSynEdit or TCsEditor shows the caret, mode, encoding and more automatically. Linking `ListView`, `FileTree` or `SearchBox` shows their state in the message panel.
- It does not use or take over the application's own events (`OnCursorChange` etc.). The editors and lists get an added "notify target" (`TCStatusNotifier`); TCStatusBar registers there. Existing interfaces and behavior are unchanged.
- `uCStatusBar` does not `uses` any editor or list unit (only `uCXLang`). Dependency direction: editors/lists → `uCStatusBar`.
- Texts come from CXLang (Japanese / English).

### 1.1 Not included

- Modified / read-only indicator, line-ending (CRLF/LF) display.
- Operating by clicking a panel.
- Links with TCTreeView, TCFindFile, TCGrepFile.

## 2. Panel layout

| Index | Content | Example | Width (96 DPI) |
|---|---|---|---|
| 0 | Insert / overwrite | `INS`, `OVR` | 60 |
| 1 | Line, column | `Ln 12, Col 5` | 140 |
| 2 | Encoding | `UTF-8` | 100 |
| 3 | Selection, total lines | `Sel 24 chars / 380 lines`, `380 lines` | 180 |
| 4 | Language | `markdown` | 100 |
| 5 | Message | `3 items selected` | 300 |

- Indices can be changed with `ModePanel`, `PositionPanel`, `EncodingPanel`, `SelectionPanel`, `LanguagePanel`, `MessagePanel`. `-1` hides the item.
- Panels are added up to the index a linked component needs (editor: 0–4, list/search: 5). Existing panels are not touched. `SimplePanel` is set to `False` only when panels are added.
- Indices are not compacted (an index set to `-1` stays empty).

## 3. Types

```pascal
TCEditStatus = record
  Ready: Boolean;          // False empties the editor panels
  Line, Column: Integer;   // 1-based
  Overwrite: Boolean;
  SelLength: Integer;      // selected characters (0 = none)
  LineCount: Integer;
  Encoding: string;        // 'UTF-8' etc.
  Language: string;
end;

TCStatusNotifier = class        // list of listeners; one per component that has state
  procedure Add(AListener: TNotifyEvent);      // duplicates are merged
  procedure Remove(AListener: TNotifyEvent);
  procedure Notify(ASender: TObject);          // iterates a copy (listeners may add/remove)
end;

ICStatusSource = interface  function GetStatusNotifier: TCStatusNotifier;
ICEditStatusSource = interface(ICStatusSource)  procedure GetEditStatus(out AStatus: TCEditStatus);
ICMessageSource    = interface(ICStatusSource)  function GetStatusMessage: string;
```

- The interfaces are CORBA (no reference counting). `Supports` on a CORBA interface does not succeed for a parent interface, so lookups use `ICEditStatusSource` or `ICMessageSource`.

## 4. TCStatusBar

### 4.1 Properties, methods, events

| Name | Description |
|---|---|
| `Editor: TComponent` | A component with `ICEditStatusSource`. Others raise `EInvalidOperation` (the previous link is kept) |
| `ListView`, `FileTree`, `SearchBox: TComponent` | Components with `ICMessageSource`. Others raise `EInvalidOperation` |
| `…Panel: Integer` | See chapter 2. Defaults 0–5 |
| `PositionFormat: string` | `Format(fmt, [line, column])`. Empty uses `sStbPosition` |
| `Message: string` (run time, read-only) | Current text of the message panel |
| `ShowMessage(AText)` | Shows text in the message panel |
| `UpdateStatus` | Refreshes from the editor's current state |
| `OnEditStatus(Sender, AStatus)` | Right after the editor panels are updated |
| `OnMessage(Sender, ASource, var AText)` | Just before a message is shown; changing `AText` changes the text |

### 4.2 Behavior

1. On linking: detach from the previous component → `FreeNotification` → `Notifier.Add(@SourceChanged)` → add panels → display. At design time (`csDesigning`) it does not register (it only adds panels).
2. Notification (`SourceChanged`): if the sender is `Editor`, `UpdateStatus`; otherwise the sender's `GetStatusMessage` goes to the message panel. With several linked components, the text from the one that notified last is shown.
3. `UpdateStatus`: `GetEditStatus` → if `Ready=False`, empty the five editor panels → set each panel text. Panels whose text is unchanged are not assigned (avoids flicker). A broken format string does not raise.
4. When a linked component is destroyed (`Notification`): its registration vanishes with it, so it is not removed; the field becomes `nil` and the editor panels are emptied.
5. On its own destruction: registrations are removed.

## 5. Encoding names

| TCMEncoding (Monaco, sEditor) | TCFileEncoding (TCSynEdit) | Shown |
|---|---|---|
| ceUTF8 | feUTF8 (no BOM) | `UTF-8` |
| ceUTF8BOM | feUTF8 and `HasBOM` | `UTF-8 BOM` |
| ceUTF16LE | feUTF16LE | `UTF-16 LE` |
| ceUTF16BE | feUTF16BE | `UTF-16 BE` |
| ceCP932 | feANSI_SJIS | `Shift_JIS` |
| – | feEUCJP | `EUC-JP` |

The conversion happens inside each editor's `GetEditStatus`.

## 6. What was added to other components

Each creates `FStatusNotifier` on first use and frees it on destruction. With no registration nothing happens. Existing events are called in the same order.

| Component | Interface added | Notifies at | Text / value |
|---|---|---|---|
| TCSynEdit | ICEditStatusSource | end of `StatusChanged`, `EncodingType` change, `Language` change, after `LoadFromFile` | line=`CaretY`, column=`CaretX`, overwrite=`not InsertMode`, selection=`UTF8Length(SelText)`, lines=`Lines.Count` |
| TCMonacoEditor | ICEditStatusSource; read-only `Overwrite` added (also `TCMMonacoView.Overwrite`) | ready, text change, cursor, mode, active tab switch, document list change, document change (visible one), `Encoding`/`Language` change | line count is recounted only when the text changes or the document switches (not every time) |
| TCsEditor | ICEditStatusSource; read-only `Overwrite` added | end of `InnerStatus`, ready, active tab switch, document change (visible one), document list change, `Encoding`/`Language` change | selection uses `GetSelLength` only while something is selected |
| TCListView | ICMessageSource | `NotifyFolderChanged`, selection change (after throttling) | selected: `sStbSelItems`, none: `sStbItems` (`Items.Count`) |
| TCFileTree | ICMessageSource | end of `DoSelectionChanged` | `SelectedPath` |
| TCSearchBox | ICMessageSource | search start, the result-flush timer (only while searching; not per hit), finish, `ClearSearch` | searching: `sStbSearching`, finished: `sStbFound` (`sStbFoundMax` at the limit), otherwise empty |

For TCSynEdit and TCsEditor, caret notifications arrive when SynEdit publishes status changes (painting, key and mouse operations). If only `CaretX` is changed from code and nothing has been painted, the notification waits for the next paint (`OnCaretChangeEvent` behaves the same).

## 7. CXLang strings

| ID | Japanese | English |
|---|---|---|
| `sStbInsert` | 挿入 | INS |
| `sStbOverwrite` | 上書 | OVR |
| `sStbPosition` | `%d 行 : %d 桁` | `Ln %d, Col %d` |
| `sStbSelection` | `選択 %d 文字 / 全 %d 行` | `Sel %d chars / %d lines` |
| `sStbLines` | `全 %d 行` | `%d lines` |
| `sStbItems` | `%d 個の項目` | `%d items` |
| `sStbSelItems` | `%d 個の項目を選択` | `%d items selected` |
| `sStbSearching` | `検索中… %d 件` | `Searching... %d found` |
| `sStbFound` | `%d 件` | `%d found` |
| `sStbFoundMax` | `%d 件（上限に達しました）` | `%d found (limit reached)` |

## 8. Files

| File | Content |
|---|---|
| `source/uCStatusBar.pas` | New. Types, `TCStatusNotifier`, `TCStatusBar` |
| `source/cSynedit.pas`, `uCmonacos.pas`, `uCmmonacoview.pas`, `uCsEditor.pas`, `CListView.pas`, `CFileTree.pas`, `uCSearchBox.pas` | The additions in chapter 6 |
| `source/uCXLang.pas` | The 10 strings of chapter 7 |
| `source/design/uCXReg.pas` | Registers `TCStatusBar` on the `CX` palette |
| `packages/cx.lpk`, `cx.pas` | `uCStatusBar` added |
| `test/tcStatusBar/` | Test (display with TCSynEdit, TCsEditor, TCListView; invalid component; destroyed component) |
| `source/res/cstatusbar_icon.lrs` | Palette icon (24, 36 and 48 px; PNGs made with `test/make_statusbar_icon.ps1`, converted with `lazres`). Added to the required files (LRS) of `cxdsgn.lpk` and read with `{$I cstatusbar_icon.lrs}` in the `initialization` of `uCXReg` |
