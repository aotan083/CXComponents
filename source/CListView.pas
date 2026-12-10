{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
unit CListView;

{$mode objfpc}{$H+}
{$WARN 4055 OFF} // 順序型⇔ポインターの変換（Win32 API の引数のため意図的）

interface

uses
  Classes, SysUtils, Controls, ComCtrls, ShellCtrls, Windows, ActiveX,
  ShlObj, ShellAPI, Messages, Graphics, Dialogs, Forms, Clipbrd, LMessages,
  LazUTF8, ExtCtrls, CommCtrl, Menus, uCStatusBar, CShellNotify, CShellMenu, CShellDragDrop, CShellOleDrop, CShellOleDrag;

type

  { TCListView }

  // 項目情報（並べ替え・表示用に、フォルダー列挙時にまとめて取得して保持する）
  TCItemInfo = class
  public
    IsDir: Boolean;
    DateStr: string; // 更新日時（YYYY/MM/DD HH:NN）
  end;

  // 検索結果の項目情報（検索結果の表示のとき、各項目の Data に入れる）
  TCResultInfo = class
  public
    FullPath: string;  // 項目のフルパス
    IsDir: Boolean;
  end;

  // 並べ替えの鍵（並べ替えの前に全項目分を 1 回だけ作り、比べるときは文字列を作り直さない）
  TCSortKey = record
    IsDir: Boolean;
    Name: UnicodeString;     // 名前（同じ値のときの比べにも使う）
    Key: UnicodeString;      // 並べ替えの列の文字列（名前の列のときは Name と同じ）
  end;

  // 一覧の 1 行分（仮想表示：TListItem は持たず、画面に見える行だけ文字列にして渡す）
  TCEnt = record
    Name: string;     // 名前（UTF-8）
    Path: string;     // フルパス（検索結果の表示のときだけ。通常の表示は空）
    Date: string;     // 更新日時（YYYY/MM/DD HH:NN）
    Size: Int64;
    Attr: LongInt;    // 属性（faDirectory など）
    Img: Integer;     // システムのアイコン番号（-2 = まだ取っていない）
    Flags: Byte;      // 作業用（1 = 選択、2 = フォーカス、4 = 削除予定）
  end;

  TCListView = class(TShellListView, ICMessageSource)
  private
    FStatusNotifier: TCStatusNotifier;   // TCStatusBar への知らせ先（使うときに作る）
    FOnFolderChanged: TNotifyEvent;    // フォルダー変更イベント
    FFolderLinks: array of TNotifyEvent; // フォルダーが変わった知らせの受け手（AddFolderLink）
    // --- 検索結果の表示 ---
    FResultsMode: Boolean;             // 検索結果を出している
    FResultFolder: string;             // 検索したフォルダー（結果の表示を終えたら、ここの中身に戻る）
    FOnSelectionChanged: TNotifyEvent; // 選択変更イベント
    FLastRoot: string;                 // 前回通知時の Root（変更検出用）
    FSelectionDirty: Boolean;          // 選択変更の通知待ちフラグ
    FSortColumn: Integer;
    FSortAscending: Boolean;
    FInResize: Boolean; // リサイズループ防止フラグ
    FColumnResizePending: Boolean; // 列幅再計算の予約済みフラグ（重複予約防止）
    FSortPending: Boolean;         // 並べ替えの予約済みフラグ（重複予約防止）
    FSortDirty: Boolean;           // 並べ替えが必要（項目が足されてから、まだ並べ替えていない）。並べ替えを終えると下りる
    FSortKeys: array of TCSortKey; // 並べ替えの間だけ持つ鍵
    FEnts: array of TCEnt;         // 一覧の全行（表示の順）。仮想表示（OwnerData）の中身
    FCount: Integer;               // FEnts の行数（FEnts の長さは余裕を持たせてある。それより後ろは全部 0）
    FEntsRoot: string;             // 行（FEnts）がどのフォルダーのものか（別のフォルダーに変わったら、前の行を捨てる）
    FEntsFinal: Boolean;           // 読み込みが終わり、Items.Count に反映済み（次に基底が足し始めたら、最初から作り直す）
    FImgLarge: Boolean;            // 行のアイコン番号（Img）を、大アイコンのイメージリストで取った
    FLastSelCount: Integer;        // 前回確認した選択数
    FLastColWidths: array[0..3] of Integer; // 自動調整で最後に設定した列幅（手動変更の検出用）
    FUserSizedColumns: Boolean;    // ユーザーが列幅を手動で変えたら True（自動調整を止める）

    // --- フォルダー変更監視 ---
    FNotifyRootID: ULONG;          // Root 直下の変更通知の登録ID
    FNotifyParentID: ULONG;        // Root の親の変更通知の登録ID（Root 自体の削除・名前変更の検出用）
    FNotifyRoot: string;           // 通知を登録している Root
    FNotifyTimer: TTimer;          // 通知の間引き用（最後の通知から一定時間後に1回だけ更新）
    FSelectNewItems: Boolean;      // 次回更新時に、新しく現れた項目を選択状態にする（貼り付け・ドロップ後）

    // --- D&D ---
    FDragArmed: Boolean;           // マウスボタンが項目の上で押された（一定距離動いたらドラッグ開始）
    FDragButton: TMouseButton;     // ドラッグを始めたボタン（左 or 右）
    FDragStartPt: TPoint;
    FDropIdx: Integer;             // ドロップ候補として強調表示中の行（-1 = なし）
    FDragTimer: TTimer;            // ドラッグ中の自動スクロール用
    // --- 他のアプリ（エクスプローラー等）からのドロップ（OLE） ---
    FOleTarget: TCShellOleDropTarget;
    FOleDragOver: Boolean;         // 他のアプリからのドラッグが上に乗っている
    function OleResolveDrop(const AScreenPt: TPoint): string;
    procedure OleDropLeave;
    procedure OleDropped(const AFolder: string);
    // ドラッグを開始する（リストビュー自身のマウス処理が終わった後に、メッセージ経由で呼ぶ）
    procedure StartOleDrag;

    // ドロップ先フォルダーを決める（空白部分・ファイル項目 = Root、フォルダー項目 = そのフォルダー）
    procedure SetDropHilite(AIdx: Integer);
    // ドロップ候補の周りに枠を描く（WM_PAINT の後に呼ぶ）
    procedure DrawDropFrame;
    procedure DragTimerTick({%H-}Sender: TObject);

    procedure RegisterFolderNotify;
    procedure UnregisterFolderNotify;
    procedure HandleShellNotify(AWParam: WPARAM; ALParam: LPARAM);
    // 変更通知を行単位で反映する（削除・名前変更・内容更新）。反映できない変更があれば全件読み直す
    procedure ApplyPendingChanges;
  public
  private
    // シェル経由の名前変更（非同期）
    procedure DoAsyncRename(Data: PtrInt);
    procedure NotifyTimerTick({%H-}Sender: TObject);
    // 表示中のフォルダーが消えた場合、存在する親フォルダーまで遡って表示する
    procedure NavigateToExistingParent;

    function GetAutoFitNameColumn: Boolean;
    procedure SetAutoFitNameColumn(AValue: Boolean);

    procedure NotifyFolderChanged; // フォルダー変更イベントの呼び出し（OnFolderChanged のあとに、受け手へも知らせる）
    // 検索結果の表示をやめる（列・行を片づけるだけ。中身の読み直し・知らせはしない）
    procedure LeaveResultsMode;
    // 検索結果の表示：名前を変えた項目の、名前とパスを書き換える
    procedure ApplyResultRename(const AOldPath, ANewName: string);
    // 検索結果の背景の右クリック：「表示」「並べ替え」だけのメニュー
    procedure ShowResultsBackgroundMenu(const APoint: TPoint);
    // Root と選択の変化を検出して、イベントをまとめて1回ずつ発行する
    procedure CheckStateChanged;
    procedure InternalAppIdle(Sender: TObject; var Done: Boolean);
    // ソート用の比較関数
    function CompareKeys(const K1, K2: TCSortKey): Integer;
    // 行 1 つ分の並べ替えの鍵を作る
    procedure FillSortKey(AIdx: Integer; var AKey: TCSortKey);
    procedure FillSortKeyOf(const E: TCEnt; var AKey: TCSortKey);
    procedure SortOrder(var AOrd: array of Integer);
    // 通知で知った新しいファイル・フォルダーの行を作る（並びへの挿入は呼び出し側）。
    // 作れなかった（全件読み直しが必要）ときは ANeedFull = True。表示しない・もう無いときは E.Name = ''
    procedure BuildCreatedEnt(const APath: string; out E: TCEnt; out ANeedFull: Boolean);
    // --- 仮想表示の行（FEnts）---
    function EntCount: Integer;
    function EntPath(I: Integer): string;
    function EntCellOf(const E: TCEnt; ACol: Integer): string;
    function EntCell(I, ACol: Integer): string;
    function EntIconIndex(I: Integer): Integer;
    procedure ClearEnts;
    function GetRootEx: string;
    procedure BeginEditAt(I: Integer);
    procedure EditedAt(I: Integer; var S: string);
    procedure CheckRootChange;
    procedure SetRootEx(const AValue: string);
    procedure EntOpenSlot(APos: Integer);
    procedure CompactEnts;
    procedure ReorderEnts(const AOrd: array of Integer);
    procedure SetEntCount(N: Integer);
    procedure LoadPassEnded;
    procedure EnsureSysImages;
    function IndexOfPath(const APath: string): Integer;
    function IndexAtPos(X, Y: Integer): Integer;
    // --- 選択・フォーカス（Windows のメッセージで直接扱う。10 万件でも 1 回の呼びで済む）---
    function SelNext(AFrom: Integer): Integer;
    function IsSelIdx(I: Integer): Boolean;
    procedure SetItemState(I: Integer; AMask, AState: UINT);
    function FocusIdx: Integer;
    function SelectedCount: Integer;
    procedure SelectOnly(I: Integer);
    procedure MarkSelection;
    procedure RestoreSelection;
    procedure EnsureVisibleIdx(I: Integer);
    procedure ApplySort; // ソート実行ヘルパー
    procedure PopulateFileDateTimes; // 全アイテムへ更新日時を補完

  private
    // --- 変更通知の差分反映 ---
    FPendingChanges: TStringList;  // Strings = パス1 + #1 + パス2、Objects = イベント
    FNeedFullRefresh: Boolean;     // 行単位で反映できない変更があった（全件読み直す）
    // --- 項目情報のキャッシュ（並べ替えでディスクへ問い合わせないため） ---
    // （メソッドの後にフィールドを置くため、可視性セクションを開き直す）
    FItemInfo: TStringList;        // 名前 → TCItemInfo（表示中フォルダーの全項目）
    FItemInfoRoot: string;         // キャッシュを作ったときの Root
    // 表示中フォルダーを1回だけ列挙して、全項目のフォルダー判定・更新日時を取得する
    procedure RebuildItemInfo;
    // 名前から項目情報を得る（Root が変わっていれば作り直す）。見つからなければ nil
    function FindItemInfo(const AName: string): TObject;

    procedure DisplayShellContextMenu(const APath: string; const APoint: TPoint; IsFolderContext: Boolean);
    function PerformFileOperation(AOp: UINT; const ASource, ADest: string; AAllowUndo: Boolean = True): Boolean;
    function GetPIDLFromPath(const APath: string): PItemIDList;
    procedure DoAsyncRefresh(Data: PtrInt);
    procedure DoAsyncSort(Data: PtrInt);
    procedure DoAsyncColumnResize(Data: PtrInt); // ← 追加：列幅再計算を非同期化
    procedure InternalOnEdited(Sender: TObject; Item: TListItem; var S: string);
    procedure DoColumnClick(Sender: TObject; AColumn: TListColumn);
    procedure DoAddItemHandler(Sender: TObject; const APath: string; const AItem: TRawByteSearchRec; var CanAdd: Boolean);

    // 独自作成メソッド
    function CreateNewFolderInRoot: string;
    function CreateNewFileInRoot(const AExtension: string = '.txt'): string;
    procedure FocusAndRenamePath(const APath: string);
  private
    // --- 戻る・進む（フォルダーの履歴） ---
    FHistory: TStringList;         // 移動したフォルダーの履歴（古い順）
    FHistIndex: Integer;           // 履歴上の現在位置（-1 = 履歴なし）
    FHistSkip: string;             // 戻る・進むで移動中のフォルダー（履歴に追加しない）
    FMaxHistory: Integer;
    FInXButton: Boolean;           // WM_XBUTTONUP の処理中（同時に届く WM_APPCOMMAND を二重に処理しない）
    // --- 右クリックメニューへの独自項目 ---
    FExtraItemMenu: TPopupMenu;
    FExtraBackgroundMenu: TPopupMenu;
    FExtraMenuPosition: TCExtraMenuPosition;
    procedure SetExtraItemMenu(AValue: TPopupMenu);
    procedure SetExtraBackgroundMenu(AValue: TPopupMenu);
  private
    // --- 表示形式 ---
    FLastViewStyle: TViewStyle;    // 前回確認した表示形式（変更検出用）
    // 右クリックメニューに「表示」「並べ替え」のサブメニューを追加する（空白部分）
    procedure AddViewSortMenus(AMenu: HMENU; ABaseID: UINT);
    procedure RecordHistory(const APath: string);
    function HistoryGo(ADelta: Integer): Boolean;
    procedure SetMaxHistory(AValue: Integer);
  protected
    // アイコン番号を覚えるウィジェットセット側のクラスを、この部品用に登録する（読み込みが速くなる）
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DblClick; override;
    procedure Resize; override;

    procedure DoSelectItem(AItem: TListItem; ASelected: Boolean); override;
    // 仮想表示：行の中身を渡す・範囲選択の変化を知る・文字入力による検索
    procedure DoGetOwnerData(Item: TListItem); override;
    function DoOwnerDataStateChange(AStartIndex, AEndIndex: Integer; AOldState,
      ANewState: TListItemStates): Boolean; override;
    function DoOwnerDataFind(AFind: TItemFind; const AFindString: string;
      const AFindPosition: TPoint; AFindData: Pointer; AStartIndex: Integer;
      ADirection: TSearchDirection; AWrap: Boolean): Integer; override;

    procedure CreateHandle; override;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    procedure WndProc(var Message: TLMessage); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // TCStatusBar 用（ICMessageSource）：項目の数・選んだ数の文と、変わったことを知らせる先
    function GetStatusNotifier: TCStatusNotifier;
    function GetStatusMessage: string;

    // フォルダー移動の窓口。内部の移動はすべてここを通す。
    // （リンクした ShellTreeView など外部からの Root 変更も、イベントは同様に発行される）
    function NavigateTo(const APath: string): Boolean;
    // 親フォルダーへ移動（ドライブのルートでは何もしない）
    function NavigateUp: Boolean;

    // 選択項目を削除する（APermanent = False: ごみ箱へ移動、True: 完全削除）
    procedure DeleteSelectedFiles(APermanent: Boolean = False);
    // 選択項目をクリップボードへコピー／切り取り（シェルのコマンドで実行）
    procedure CopySelected;
    procedure CutSelected;
    // 表示中のフォルダーへ貼り付け（シェルのコマンドで実行）
    procedure PasteToRoot;
    // すべて選択
    procedure SelectAllItems;
    procedure RenameSelectedFile;
    function GetSelectedFilePath: string;
    // 選択中の全項目のフルパスを取得する（ステータスバー等向け）
    procedure GetSelectedPaths(AList: TStrings);
    // 名前列を残り幅に自動で合わせるか。
    // ユーザーが列幅を手動で変えると False になる。True を設定すると自動調整を再開する。
    property AutoFitNameColumn: Boolean read GetAutoFitNameColumn write SetAutoFitNameColumn;
    // 次回の表示更新で、新しく現れた項目を選択状態にする（貼り付け・ドロップの直前に呼ぶ）
    procedure SelectNewItemsOnNextRefresh;
    // --- 戻る・進む ---
    // 履歴の1つ前／次のフォルダーへ移動する。存在しなくなったフォルダーは履歴から除いて飛ばす。
    // マウスの戻る／進むボタンでも呼ばれる（リンクした TCTreeView の上でのボタンを含む）。
    function GoBack: Boolean;
    function GoForward: Boolean;
    function CanGoBack: Boolean;
    function CanGoForward: Boolean;
    // 履歴を消去する（現在のフォルダーだけを残す）
    procedure ClearHistory;
    // 履歴の全部を、訪れた新しい順（先頭がいちばん新しい。進む側も含む）にフルパスで AList へ入れる。
    // 今のフォルダーの、AList の中の番号を返す（履歴がなければ -1）
    function GetHistory(AList: TStrings): Integer;
    // GetHistory の AList の AIndex 番目のフォルダーへ移る（APath は確認用。AList[AIndex] と違えば何もしない）。
    // 今の番号との差の回数だけ、戻る（AIndex が大きいとき）／進む（小さいとき）を続けて呼ぶのと同じ。
    // 移れたら True。範囲外・今と同じ番号は False
    function GoToHistory(AIndex: Integer; const APath: string): Boolean;
    // --- フォルダーが変わった知らせの受け口（OnFolderChanged は、利用者のもの。部品どうしの連動は、こちらを使う） ---
    procedure AddFolderLink(AEvent: TNotifyEvent);
    procedure RemoveFolderLink(AEvent: TNotifyEvent);
    // --- 検索結果の表示 ---
    // 検索結果を出しているか
    property ResultsMode: Boolean read FResultsMode;
    // 検索結果の表示にする。項目を消し、5 列目「フォルダー」を足す。Root は変えない（AFolder：検索したフォルダー）。
    // すでに表示中なら、中身だけ消す
    procedure BeginResults(const AFolder: string);
    // 結果を足す（検索結果の表示のときだけ。ない・読めないパスは飛ばす）
    procedure AddResult(const APath: string);
    procedure AddResults(AList: TStrings);
    // 検索結果の表示を終え、検索したフォルダーの中身に戻る（通常の表示のときは何もしない）。終えたら、フォルダーが変わった知らせを出す
    procedure EndResults;
    // --- 表示形式・並べ替え ---
    // 表示形式を切り替える（vsReport = 詳細、vsIcon = 大アイコン、vsSmallIcon = 小アイコン、vsList = 一覧）。
    // ViewStyle に直接設定してもよい（アイドル時に検出して表示を作り直す）
    procedure SetView(AStyle: TViewStyle);
    // 並べ替える（AColumn：0 = 名前、1 = サイズ、2 = 種類、3 = 更新日時）
    procedure SortBy(AColumn: Integer; AAscending: Boolean);
    property SortColumn: Integer read FSortColumn;
    property SortAscending: Boolean read FSortAscending;
    // 履歴の上限件数（既定 20、最小 2）。超えたら古いものから削除する。
    property MaxHistory: Integer read FMaxHistory write SetMaxHistory;
  published
    // 表示するフォルダー（基底と同じ。変えるとき、溜めてある行を先に捨てる）
    property Root: string read GetRootEx write SetRootEx;
    // 右クリックメニューに追加する独自メニュー（項目の上／空白部分）。処理は各メニュー項目の OnClick に書く
    property ExtraItemMenu: TPopupMenu read FExtraItemMenu write SetExtraItemMenu;
    property ExtraBackgroundMenu: TPopupMenu read FExtraBackgroundMenu write SetExtraBackgroundMenu;
    // 独自メニューを追加する位置（empTop = 先頭、empBottom = 末尾）
    property ExtraMenuPosition: TCExtraMenuPosition read FExtraMenuPosition write FExtraMenuPosition default empBottom;
    // Root が変わったとき（ダブルクリック、Enter、BackSpace、ツリー連動など）
    property OnFolderChanged: TNotifyEvent read FOnFolderChanged write FOnFolderChanged;
    // 選択項目が変わったとき（複数選択の変化は1回にまとめて通知）
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
  end;

// 名前変更後のフルパスを、表示名ではなく実際のファイル名を元に組み立てる
function BuildRenamedPath(const AOldPath, ADisplayName, ANewName: string): string;

implementation

uses
  uCXLang, Generics.Collections;

// Windows エクスプローラーと同等の自然順ソートを行う API 宣言
function StrCmpLogicalW(psz1, psz2: PWideChar): Integer; stdcall; external 'shlwapi.dll';

type
  TCNameMap = specialize TDictionary<string, PtrInt>;   // 名前（小文字）→ 行番号など

  // シェル経由の名前変更の依頼（非同期で行う）
  TListRenameJob = class
  public
    OldPath: string;
    NewName: string;
  end;

  // 列の保護されたメソッド（サイズの書式）を使うための覗き窓
  TCShellColumnPeek = class(TShellListColumn);

var
  CIconCache: TStringList = nil;          // 鍵（'\dir' または 'x' + 小文字の拡張子）→ システムのアイコン番号
  CSmallIconHandle: DWORD_PTR = 0;        // システムの小アイコンのイメージリスト
  CLargeIconHandle: DWORD_PTR = 0;        // 同、大アイコン

// システムのアイコン番号（AAttr = -1 のときは、ディスクに問い合わせる）。一覧にシステムのイメージリストも設定する
function CSysIconIndex(AListView: TCustomShellListView; const AFileName: string;
  AAttr: LongInt; ALargeImage: Boolean): Integer;
var
  FullName: WideString;
  Info: TSHFileInfoW;
  Handle: DWORD_PTR;
  ListHandle: HWND;
  Flags: DWord;
  Lvsil: LongInt;
  Attr: LongInt;
  Key: string;
  P: Integer;
begin
  Result := -1;
  FullName := WideString(AFileName);
  Attr := AAttr;
  if Attr = -1 then Attr := FileGetAttr(FullName);
  if ALargeImage then
  begin
    Flags := SHGFI_LARGEICON or SHGFI_SYSICONINDEX or SHGFI_USEFILEATTRIBUTES;
    Lvsil := LVSIL_NORMAL;
    Handle := CLargeIconHandle;
  end
  else
  begin
    Flags := SHGFI_SMALLICON or SHGFI_SYSICONINDEX or SHGFI_USEFILEATTRIBUTES;
    Lvsil := LVSIL_SMALL;
    Handle := CSmallIconHandle;
  end;
  if CIconCache = nil then
  begin
    CIconCache := TStringList.Create;
    CIconCache.CaseSensitive := True;
    CIconCache.Sorted := True;
  end;
  if (Attr <> -1) and ((Attr and faDirectory) <> 0) then Key := '\dir'
  else Key := 'x' + LowerCase(ExtractFileExt(AFileName));
  if ALargeImage then Key := 'L' + Key else Key := 'S' + Key;
  if (Handle <> 0) and CIconCache.Find(Key, P) then
    Result := PtrInt(CIconCache.Objects[P])
  else
  begin
    Handle := SHGetFileInfoW(PWideChar(FullName), Attr, Info, SizeOf(Info), Flags);
    if Handle = 0 then Exit;
    if ALargeImage then CLargeIconHandle := Handle else CSmallIconHandle := Handle;
    Result := Info.iIcon;
    if not CIconCache.Find(Key, P) then CIconCache.AddObject(Key, TObject(PtrInt(Result)));
  end;
  // 一覧にシステムのイメージリストを設定する（標準の関数と同じ）
  ListHandle := AListView.Handle;
  if ListView_GetImageList(ListHandle, Lvsil) = 0 then
  begin
    SetWindowLongPtrW(ListHandle, GWL_STYLE, GetWindowLong(ListHandle, GWL_STYLE) or LVS_SHAREIMAGELISTS);
    ListView_SetImageList(ListHandle, Handle, Lvsil);
  end;
end;

// 表示名が「拡張子なしの実ファイル名」になっている場合（将来の拡張子非表示）は、
// 入力された新しい名前に元の拡張子を補う。
// 表示名が実ファイル名と同じ（現状）なら、入力された名前をそのまま使う。
// フォルダーは拡張子の補完を行わない。
function BuildRenamedPath(const AOldPath, ADisplayName, ANewName: string): string;
var
  OldPath, ActualName, Ext: string;
begin
  OldPath := ExcludeTrailingPathDelimiter(AOldPath);
  ActualName := ExtractFileName(OldPath);
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(OldPath)) + ANewName;

  if DirectoryExists(OldPath) then Exit;

  Ext := ExtractFileExt(ActualName);
  if (Ext <> '') and (ADisplayName <> ActualName) and
     (ADisplayName = ChangeFileExt(ActualName, '')) then
    Result := Result + Ext;
end;

{ TCListView }

constructor TCListView.Create(AOwner: TComponent);
var
  NewCol: TListColumn;
  i: Integer;
begin
  inherited Create(AOwner);
  ReadOnly := True;
  // ドラッグは一定距離マウスを動かしたときに自前で開始する（クリック・名前変更との誤作動を防ぐ）
  DragMode := dmManual;
  ViewStyle := vsReport;
  MultiSelect := True;
  FInResize := False;

  // 基底クラス（TShellListView）の列幅自動調整を止める。
  // 基底側は Resize のたびにスクロールバー込みの Width を基準に列幅を再設定するため、
  // 縦スクロールバー表示中に横スクロールバーが出入りして Resize が循環し、
  // 自前の列幅調整（DoAsyncColumnResize）とも書き換え合ってチラつく。
  AutoSizeColumns := False;

  // 描画のダブルバッファは、LCL の DoubleBuffered ではなく
  // Windows リストビュー自身の仕組み（LVS_EX_DOUBLEBUFFER）を使う（CreateWnd で設定）

  ObjectTypes := [otFolders, otNonFolders];
  OnEdited := @InternalOnEdited;
  OnColumnClick := @DoColumnClick;
  OnAddItem := @DoAddItemHandler;

  FSortColumn := 2;
  FSortAscending := True;
  FLastViewStyle := vsReport;
  // アイコン表示でも並べ替えの順に自動で整列する
  IconOptions.AutoArrange := True;

  // --------------------------------------------------
  // ヘッダー列名をすべて日本語表記に揃える
  // --------------------------------------------------
  if Columns.Count >= 1 then Columns[0].Caption := sLvColName;
  if Columns.Count >= 2 then Columns[1].Caption := sLvColSize;
  if Columns.Count >= 3 then Columns[2].Caption := sLvColType;

  // 4番目の列（Index 3）として「更新日時」を追加
  NewCol := Columns.Add;
  NewCol.Caption := sLvColDate;
  NewCol.Width := 140;
  NewCol.Alignment := taLeftJustify;
  // 列の AutoSize は、項目の文字を設定するたびに全行を測り直す。仮想表示では描画のたびに起きるので使わない
  for i := 0 to Columns.Count - 1 do Columns[i].AutoSize := False;

  FPendingChanges := TStringList.Create;
  FNeedFullRefresh := False;

  FItemInfo := TStringList.Create;
  FItemInfo.CaseSensitive := False;
  FItemInfo.Duplicates := dupIgnore;
  FItemInfo.OwnsObjects := True;
  FItemInfoRoot := '';

  FDropIdx := -1;
  FEnts := nil;
  FCount := 0;
  FEntsFinal := False;
  FHistory := TStringList.Create;
  FHistIndex := -1;
  FHistSkip := '';
  FMaxHistory := 20;
  FExtraItemMenu := nil;
  FExtraBackgroundMenu := nil;
  FExtraMenuPosition := empBottom;

  FLastRoot := '';
  FSelectionDirty := False;
  FUserSizedColumns := False;
  for i := Low(FLastColWidths) to High(FLastColWidths) do
    FLastColWidths[i] := -1; // 未設定（初回の自動調整は必ず行う）

  FNotifyRootID := 0;
  FNotifyParentID := 0;
  FNotifyRoot := '';
  FSelectNewItems := False;
  FNotifyTimer := TTimer.Create(Self);
  FNotifyTimer.Enabled := False;
  FNotifyTimer.Interval := 300;
  FNotifyTimer.OnTimer := @NotifyTimerTick;

  FDragArmed := False;
  FDropIdx := -1;
  FDragTimer := TTimer.Create(Self);
  FDragTimer.Enabled := False;
  FDragTimer.Interval := 80;
  FDragTimer.OnTimer := @DragTimerTick;

  // Root の変化は、変更元（内部の移動・ツリー連動・フォーム側からの設定）に関係なく
  // アイドル時にまとめて検出する。Root の書き込みは基底クラスで仮想化されていないため。
  Application.AddOnIdleHandler(@InternalAppIdle);
end;

destructor TCListView.Destroy;
begin
  FreeAndNil(FStatusNotifier);
  if FNotifyTimer <> nil then
    FNotifyTimer.Enabled := False;
  if FDragTimer <> nil then
    FDragTimer.Enabled := False;
  // 自分がドラッグ元のまま破棄される場合に備えて解除する
  ShellDragAbandon(Self);
  if FOleTarget <> nil then
  begin
    if HandleAllocated then
      OleDropRevoke(Handle, FOleTarget)
    else
      OleDropRevoke(0, FOleTarget);
  end;
  UnregisterFolderNotify;
  // 未実行の非同期呼び出し（DoAsyncSort 等）を取り消し、破棄後の実行を防ぐ
  Application.RemoveAsyncCalls(Self);
  Application.RemoveOnIdleHandler(@InternalAppIdle);
  inherited Destroy;
  FreeAndNil(FItemInfo);
  FreeAndNil(FPendingChanges);
  FreeAndNil(FHistory);
end;

// ---------------------------------------------------------------
// フォルダー変更監視
// ---------------------------------------------------------------

// LCL は、一覧が空にされたとき（LVN_DELETEALLITEMS・LVN_DELETEITEM）、項目を 1 つずつ Free する。
// 仮想表示では項目は 1 つの使い回しなので、それを Free されると壊れる。ここで止めて、行（FEnts）を空にするだけにする
// 仮想表示（OwnerData）にする。ウィンドウの作成の直前でないと、親のないうちにウィンドウを作ろうとして失敗する。
// 行は FEnts（配列）に持ち、見える行だけ DoGetOwnerData で文字列にする
procedure TCListView.CreateHandle;
begin
  if not OwnerData then OwnerData := True;
  inherited CreateHandle;
end;

procedure TCListView.CreateWnd;
const
  CLVS_EX_DOUBLEBUFFER = $00010000;
begin
  inherited CreateWnd;
  // Windows リストビューのダブルバッファを有効にする（チラつき防止・描画の軽量化）
  SendMessage(Handle, LVM_SETEXTENDEDLISTVIEWSTYLE, CLVS_EX_DOUBLEBUFFER, CLVS_EX_DOUBLEBUFFER);
  // ハンドルが作り直されたら登録し直す（通知・ドロップの宛先がハンドルのため）
  RegisterFolderNotify;
  if not (csDesigning in ComponentState) then
  begin
    FOleTarget := OleDropRegister(Handle, @OleResolveDrop, @OleDropLeave, @OleDropped);
    EnsureSysImages;
  end;
end;

procedure TCListView.DestroyWnd;
begin
  UnregisterFolderNotify;
  OleDropRevoke(Handle, FOleTarget);
  inherited DestroyWnd;
end;

procedure TCListView.RegisterFolderNotify;
const
  ListEvents = CSHCNE_CREATE or CSHCNE_DELETE or CSHCNE_MKDIR or CSHCNE_RMDIR or
               CSHCNE_RENAMEITEM or CSHCNE_RENAMEFOLDER or CSHCNE_UPDATEDIR or
               CSHCNE_UPDATEITEM or CSHCNE_ATTRIBUTES;
var
  ParentPath: string;
begin
  UnregisterFolderNotify;
  if csDesigning in ComponentState then Exit;
  if not HandleAllocated then Exit;
  if FResultsMode then Exit;   // 検索結果の表示のあいだは、監視しない
  if (Root = '') or not DirectoryExists(Root) then Exit;

  FNotifyRoot := Root;
  // Root 直下のみ（サブフォルダーは含めない）
  FNotifyRootID := ShellNotifyRegisterPath(Handle, Root, False, ListEvents);

  // Root 自体の削除・名前変更は、親フォルダー側の変更として通知される
  ParentPath := ExtractFileDir(ExcludeTrailingPathDelimiter(Root));
  if (ParentPath <> '') and
     not SameText(ExcludeTrailingPathDelimiter(ParentPath), ExcludeTrailingPathDelimiter(Root)) then
    FNotifyParentID := ShellNotifyRegisterPath(Handle, ParentPath, False,
      CSHCNE_RMDIR or CSHCNE_RENAMEFOLDER or CSHCNE_DELETE);
end;

procedure TCListView.UnregisterFolderNotify;
begin
  ShellNotifyDeregister(FNotifyRootID);
  ShellNotifyDeregister(FNotifyParentID);
  FNotifyRoot := '';
end;

const
  // ドラッグ開始の予約（リストビュー自身のマウス処理が終わってから開始するため）
  CM_CSTARTDRAG = WM_USER + $5A2;
  // マウスの戻る／進むボタン
  CWM_XBUTTONUP  = $020C;
  CWM_APPCOMMAND = $0319;
  CMK_XBUTTON1 = $0020;
  CMK_XBUTTON2 = $0040;
  CAPPCOMMAND_BROWSER_BACKWARD = 1;
  CAPPCOMMAND_BROWSER_FORWARD  = 2;

// マウスの戻る／進むボタンの判定。-1 = 戻る、+1 = 進む、0 = それ以外
function XButtonDirection(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Integer;
var
  Cmd: Integer;
begin
  Result := 0;
  if AMsg = CWM_XBUTTONUP then
  begin
    // 上位ワード = ボタン番号（1 = 戻る、2 = 進む）。LCL が下位ワードのキー状態にしている場合にも対応
    if (HIWORD(DWORD(AWParam)) = 1) or ((AWParam and CMK_XBUTTON1) <> 0) then Result := -1
    else if (HIWORD(DWORD(AWParam)) = 2) or ((AWParam and CMK_XBUTTON2) <> 0) then Result := 1;
  end
  else if AMsg = CWM_APPCOMMAND then
  begin
    Cmd := HIWORD(DWORD(ALParam)) and $0FFF;
    if Cmd = CAPPCOMMAND_BROWSER_BACKWARD then Result := -1
    else if Cmd = CAPPCOMMAND_BROWSER_FORWARD then Result := 1;
  end;
end;

procedure TCListView.WndProc(var Message: TLMessage);
var
  Dir: Integer;
  Code: Integer;
  EdText: string;
begin
  // LCL は一覧が空にされたとき（LVN_DELETEALLITEMS・LVN_DELETEITEM）、項目を Free する。
  // 仮想表示では項目は 1 つの使い回しで、Free されると壊れる。ここで止めて、行（FEnts）を空にするだけにする
  if (Message.Msg = CN_NOTIFY) and OwnerData then
  begin
    Code := Integer(TLMNotify(Message).NMHdr^.code);
    // 名前の編集の終わり（LVM_EDITLABEL の編集）。取り消しのときは文字が nil
    if Code = LVN_ENDLABELEDITW then
    begin
      SetWindowLongPtrW(Handle, GWL_STYLE, GetWindowLongPtrW(Handle, GWL_STYLE) and not LVS_EDITLABELS);
      with LPNMLVDISPINFOW(TLMNotify(Message).NMHdr)^ do
        if item.pszText <> nil then
        begin
          EdText := UTF16ToUTF8(UnicodeString(item.pszText));
          EditedAt(item.iItem, EdText);
        end;
      Message.Result := 0;
      Exit;
    end;
    if (Code = LVN_DELETEALLITEMS) or (Code = LVN_DELETEITEM) then
    begin
      if Code = LVN_DELETEALLITEMS then
      begin
        ClearEnts;
        FEntsFinal := True;
        FSelectionDirty := True;
      end;
      Message.Result := 0;
      Exit;
    end;
  end;
  // マウスの戻る／進むボタン（WM_XBUTTONUP、または Windows が変換した WM_APPCOMMAND）
  Dir := XButtonDirection(Message.Msg, Message.WParam, Message.LParam);
  if Dir <> 0 then
  begin
    ShellDragLog('XButton msg=' + IntToHex(Message.Msg, 4) + ' wParam=' + IntToHex(Message.WParam, 8) +
      ' dir=' + IntToStr(Dir) + ' histIndex=' + IntToStr(FHistIndex) + ' count=' + IntToStr(FHistory.Count));
    if Message.Msg = CWM_APPCOMMAND then
    begin
      // WM_XBUTTONUP の既定処理から送られてきたものは処理済み
      if not FInXButton then
        if Dir < 0 then GoBack else GoForward;
      Message.Result := 1;
      Exit;
    end;
    FInXButton := True;
    try
      inherited WndProc(Message);
    finally
      FInXButton := False;
    end;
    if Dir < 0 then GoBack else GoForward;
    Message.Result := 1;
    Exit;
  end;
  if Message.Msg = CM_CSTARTDRAG then
  begin
    StartOleDrag;
    Message.Result := 0;
    Exit;
  end;
  if (Message.Msg = WM_PAINT) and (FDropIdx >= 0) then
  begin
    inherited WndProc(Message);
    DrawDropFrame;
    Exit;
  end;
  if Message.Msg = WM_CSHELLNOTIFY then
  begin
    HandleShellNotify(Message.WParam, Message.LParam);
    Message.Result := 0;
    Exit;
  end;
  inherited WndProc(Message);
end;

procedure TCListView.HandleShellNotify(AWParam: WPARAM; ALParam: LPARAM);
var
  Event: LongInt;
  P1, P2, R: string;

  // 表示中フォルダーそのもの、または直下の項目か
  function IsRelevant(const P: string): Boolean;
  var
    X: string;
  begin
    Result := False;
    if P = '' then Exit;
    X := ExcludeTrailingPathDelimiter(P);
    Result := SameText(X, R) or
              SameText(ExcludeTrailingPathDelimiter(ExtractFileDir(X)), R);
  end;

begin
  if not ShellNotifyDecode(AWParam, ALParam, Event, P1, P2) then Exit;
  if csDestroying in ComponentState then Exit;

  R := ExcludeTrailingPathDelimiter(Root);
  if R = '' then Exit;

  // 関係のないパスの通知は捨てる
  if not (IsRelevant(P1) or IsRelevant(P2)) then Exit;

  // 行単位で反映できる変更（削除・名前変更・内容更新）は記録し、それ以外は全件読み直しにする
  if (Event and (CSHCNE_DELETE or CSHCNE_RMDIR or CSHCNE_RENAMEITEM or CSHCNE_RENAMEFOLDER or
                 CSHCNE_UPDATEITEM or CSHCNE_ATTRIBUTES or CSHCNE_CREATE or CSHCNE_MKDIR)) <> 0 then
  begin
    // 表示中フォルダー自体の変更は、全件読み直し（または親フォルダーへの移動）で扱う
    if SameText(ExcludeTrailingPathDelimiter(P1), R) then
      FNeedFullRefresh := True
    else
      FPendingChanges.AddObject(P1 + #1 + P2, TObject(PtrInt(Event)));
  end
  else
    FNeedFullRefresh := True;

  // 変更が多すぎる場合は、行単位で追わずに全件読み直す
  if FPendingChanges.Count > 100 then
    FNeedFullRefresh := True;

  // 最後の通知から一定時間待って1回だけ更新する（タイマーを掛け直す）
  FNotifyTimer.Enabled := False;
  FNotifyTimer.Enabled := True;
end;

// ファイルサイズの表記（TShellListView と同じ形式）
function FormatShellSize(ASize: Int64): string;
const
  KB = Int64(1024);
  MB = Int64(1024) * 1024;
  GB = Int64(1024) * 1024 * 1024;
begin
  if ASize < KB then
    Result := Format('%s bytes', [IntToStr(ASize)])
  else if ASize < MB then
    Result := Format('%s kB', [IntToStr(ASize div KB)])
  else if ASize < GB then
    Result := Format('%s MB', [IntToStr(ASize div MB)])
  else
    Result := Format('%s GB', [Format('%.1n', [ASize / GB])]);
end;

// 更新日時の表記（YYYY/MM/DD HH:NN。RebuildItemInfo と同じ）
function FormatFindDate(const AFD: WIN32_FIND_DATAW): string;
var
  LocalFT: TFileTime;
  ST: TSystemTime;
begin
  Result := '';
  LocalFT := Default(TFileTime);
  ST := Default(TSystemTime);
  if FileTimeToLocalFileTime(AFD.ftLastWriteTime, LocalFT) and FileTimeToSystemTime(LocalFT, ST) then
    Result := Format('%.4d/%.2d/%.2d %.2d:%.2d', [ST.wYear, ST.wMonth, ST.wDay, ST.wHour, ST.wMinute]);
end;

procedure TCListView.BuildCreatedEnt(const APath: string; out E: TCEnt; out ANeedFull: Boolean);
var
  P, Nm, MaskText: string;
  FD: WIN32_FIND_DATAW;
  H: HANDLE;
  IsDir, IsHidden: Boolean;
  Info: TCItemInfo;
begin
  E := Default(TCEnt);
  E.Img := -2;
  ANeedFull := True;   // 既定は「全件読み直し」。作れた（または作らなくてよい）と分かったときだけ下ろす
  // 並べ替えの途中・検索結果の表示・貼り付け後の選択の予約があるときは、今までどおり全件読み直す
  if FResultsMode or FSortDirty or FSelectNewItems then Exit;
  // 名前の絞り込み（Mask）があるときは、一致の判定が複雑なので全件読み直す
  MaskText := Trim(Mask);
  if (MaskText <> '') and (MaskText <> '*') and (MaskText <> '*.*') then Exit;
  P := ExcludeTrailingPathDelimiter(APath);
  Nm := ExtractFileName(P);
  if Nm = '' then Exit;
  FD := Default(WIN32_FIND_DATAW);
  H := FindFirstFileW(PWideChar(ShellLongPathW(P)), FD);
  if H = INVALID_HANDLE_VALUE then
  begin
    ANeedFull := False;   // もう無い（すぐ消えた）。消える知らせが別に来る
    Exit;
  end;
  Windows.FindClose(H);
  IsDir := (FD.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) <> 0;
  IsHidden := (FD.dwFileAttributes and FILE_ATTRIBUTE_HIDDEN) <> 0;
  // 読み込み（LCL）と同じ条件で、表示してよいか
  if (IsHidden and not (otHidden in ObjectTypes)) or
     (IsDir and not (otFolders in ObjectTypes)) or
     ((not IsDir) and not (otNonFolders in ObjectTypes)) then
  begin
    ANeedFull := False;   // 表示しない項目
    Exit;
  end;
  E.Name := Nm;
  E.Attr := FD.dwFileAttributes;
  E.Size := (Int64(FD.nFileSizeHigh) shl 32) or FD.nFileSizeLow;
  E.Date := FormatFindDate(FD);
  // 項目情報（フォルダーか・日時）にも足す
  if not SameText(ExcludeTrailingPathDelimiter(FItemInfoRoot), ExcludeTrailingPathDelimiter(Root)) then
    RebuildItemInfo;
  if FItemInfo.IndexOf(Nm) < 0 then
  begin
    Info := TCItemInfo.Create;
    Info.IsDir := IsDir;
    Info.DateStr := E.Date;
    FItemInfo.AddObject(Nm, Info);
  end;
  ANeedFull := False;
end;

procedure TCListView.ApplyPendingChanges;
const
  PendBase = $40000000;   // 辞書の値：これ未満 = 既存の行（行番号 + 1）、以上 = 今回足す行（番号 + 1）
var
  i, N, Sep, Lo, Hi, Mid, Dead, PendN: Integer;
  Entry, P1, P2, R, NmOld, NmNew: string;
  Ev: LongInt;
  NeedFull, NeedPost, NeedFullNow: Boolean;
  Names: TCNameMap;
  Pend: array of TCEnt;
  E: TCEnt;
  V: PtrInt;
  W32Data: WIN32_FIND_DATAW; // FindData は TCustomListView のメソッド名と重複するため使わない
  H: HANDLE;
  NewKey, ProbeKey: TCSortKey;

  function InRoot(const P: string): Boolean;
  begin
    Result := (P <> '') and
      SameText(ExcludeTrailingPathDelimiter(ExtractFileDir(ExcludeTrailingPathDelimiter(P))), R);
  end;

  function NameOf(const P: string): string;
  begin
    Result := ExtractFileName(ExcludeTrailingPathDelimiter(P));
  end;

  function Lookup(const AName: string): PtrInt;
  begin
    if not Names.TryGetValue(UTF8LowerCase(AName), Result) then Result := 0;
  end;

  // 行を消す予約（行そのものは、あとでまとめて詰める）
  procedure Kill(const AName: string; AValue: PtrInt);
  begin
    Names.Remove(UTF8LowerCase(AName));
    if AValue >= PendBase then
      Pend[AValue - PendBase - 1].Flags := Pend[AValue - PendBase - 1].Flags or 4
    else
    begin
      FEnts[AValue - 1].Flags := FEnts[AValue - 1].Flags or 4;
      Inc(Dead);
    end;
  end;

begin
  R := ExcludeTrailingPathDelimiter(Root);
  N := EntCount;
  NeedFull := False;
  NeedPost := False;
  Dead := 0;
  PendN := 0;
  Pend := nil;
  W32Data := Default(WIN32_FIND_DATAW);

  Names := TCNameMap.Create;
  try
    for i := 0 to N - 1 do
      Names.AddOrSetValue(UTF8LowerCase(FEnts[i].Name), i + 1);
    for i := 0 to FPendingChanges.Count - 1 do
    begin
      Entry := FPendingChanges[i];
      Ev := LongInt(PtrInt(FPendingChanges.Objects[i]));
      Sep := Pos(#1, Entry);
      P1 := Copy(Entry, 1, Sep - 1);
      P2 := Copy(Entry, Sep + 1, MaxInt);

      if (Ev and (CSHCNE_DELETE or CSHCNE_RMDIR)) <> 0 then
      begin
        // 削除：その行を消す
        if InRoot(P1) then
        begin
          V := Lookup(NameOf(P1));
          if V > 0 then Kill(NameOf(P1), V);
        end;
      end
      else if (Ev and (CSHCNE_RENAMEITEM or CSHCNE_RENAMEFOLDER)) <> 0 then
      begin
        NeedPost := True;
        if InRoot(P1) and InRoot(P2) then
        begin
          // 表示中フォルダー内での名前変更：その行の名前だけを変える
          NmOld := NameOf(P1);
          NmNew := NameOf(P2);
          V := Lookup(NmOld);
          if V = 0 then
          begin
            // 名前の編集で既に新しい名前になっている場合は、何もしなくてよい
            if Lookup(NmNew) = 0 then NeedFull := True;
          end
          else if (Lookup(NmNew) <> 0) or (V >= PendBase) then
            NeedFull := True // 同名の行が既にある（上書き等）／作ったばかりの行の名前変更
          else
          begin
            Names.Remove(UTF8LowerCase(NmOld));
            FEnts[V - 1].Name := NmNew;
            FEnts[V - 1].Img := -2;
            Names.AddOrSetValue(UTF8LowerCase(NmNew), V);
          end;
        end
        else if InRoot(P1) then
        begin
          // 他のフォルダーへ移動（ごみ箱への削除を含む）：その行を消す
          V := Lookup(NameOf(P1));
          if V > 0 then Kill(NameOf(P1), V);
        end
        else
          // 他のフォルダーから移動してきた（追加）：全件読み直す
          NeedFull := True;
      end
      else if (Ev and (CSHCNE_CREATE or CSHCNE_MKDIR)) <> 0 then
      begin
        // 作成：全件を読み直さず、並びの正しい位置に 1 件だけ足す（足すのは、ここでの処理が済んでから）
        if InRoot(P1) and (Lookup(NameOf(P1)) = 0) then
        begin
          BuildCreatedEnt(P1, E, NeedFullNow);
          if NeedFullNow then NeedFull := True
          else if E.Name <> '' then
          begin
            if PendN >= Length(Pend) then SetLength(Pend, PendN + 16);
            Pend[PendN] := E;
            Inc(PendN);
            Names.AddOrSetValue(UTF8LowerCase(E.Name), PendBase + PendN);
          end;
        end;
      end
      else if (Ev and (CSHCNE_UPDATEITEM or CSHCNE_ATTRIBUTES)) <> 0 then
      begin
        NeedPost := True;
        // 内容の更新：その行のサイズを更新する（更新日時は後でまとめて反映）
        if InRoot(P1) then
        begin
          V := Lookup(NameOf(P1));
          if V = 0 then
            NeedFull := True // まだ一覧にない（作成直後など）
          else if V < PendBase then
          begin
            H := FindFirstFileW(PWideChar(ShellLongPathW(ExcludeTrailingPathDelimiter(P1))), W32Data);
            if H <> INVALID_HANDLE_VALUE then
            begin
              Windows.FindClose(H);
              if (W32Data.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) = 0 then
                FEnts[V - 1].Size := (Int64(W32Data.nFileSizeHigh) shl 32) or W32Data.nFileSizeLow;
            end;
          end;
        end;
      end
      else
        NeedFull := True;

      if NeedFull then Break;
    end;

    if not NeedFull then
    begin
      // 行の追加・削除をまとめて反映する（選択は、行の移動に合わせて付け替える）
      if (Dead > 0) or (PendN > 0) then
      begin
        MarkSelection;
        if Dead > 0 then CompactEnts;
        for i := 0 to PendN - 1 do
        begin
          if (Pend[i].Flags and 4) <> 0 then Continue;
          FillSortKeyOf(Pend[i], NewKey);
          Lo := 0;
          Hi := FCount;
          while Lo < Hi do
          begin
            Mid := (Lo + Hi) div 2;
            FillSortKeyOf(FEnts[Mid], ProbeKey);
            if CompareKeys(ProbeKey, NewKey) <= 0 then Lo := Mid + 1 else Hi := Mid;
          end;
          EntOpenSlot(Lo);
          FEnts[Lo] := Pend[i];
        end;
        SetEntCount(FCount);
        RestoreSelection;
        Repaint;
      end;
    end;
  finally
    Names.Free;
  end;

  FPendingChanges.Clear;

  if NeedFull then
  begin
    DoAsyncRefresh(0);
    Exit;
  end;

  // 更新日時・種類を反映し、並べ直す（いずれもディスクへの問い合わせは列挙1回のみ）。作成・削除だけなら要らない
  if NeedPost then
  begin
    PopulateFileDateTimes;
    ApplySort;
  end;
  FSelectionDirty := True;
end;

procedure TCListView.DoAsyncRename(Data: PtrInt);
var
  Job: TListRenameJob;
begin
  Job := TListRenameJob(Data);
  try
    if csDestroying in ComponentState then Exit;
    // 成功時の表示更新はフォルダー変更監視に任せる。
    // 失敗時はシェルが理由を表示するので、表示を元に戻すため読み直す
    if not ShellRenameItem(Handle, Job.OldPath, Job.NewName) then
      DoAsyncRefresh(0)
    else if FResultsMode then
      ApplyResultRename(Job.OldPath, Job.NewName);
  finally
    Job.Free;
  end;
end;

procedure TCListView.NotifyTimerTick({%H-}Sender: TObject);
begin
  // 名前の編集中・ドラッグ中は保留（タイマーは止めず、次の周期で再判定する）
  // （ドロップ先として強調表示中の項目が作り直されないよう、他のコントロールからのドラッグ中も保留）
  if IsEditing or Dragging or ShellDragIsActive or FOleDragOver then Exit;

  FNotifyTimer.Enabled := False;
  if csDestroying in ComponentState then Exit;

  if (Root <> '') and not DirectoryExists(Root) then
  begin
    FPendingChanges.Clear;
    FNeedFullRefresh := False;
    NavigateToExistingParent;
  end
  else if FNeedFullRefresh then
  begin
    FPendingChanges.Clear;
    FNeedFullRefresh := False;
    DoAsyncRefresh(0);
  end
  else if FPendingChanges.Count > 0 then
    // 削除・名前変更・内容更新だけなら、その行だけを更新する（全件は読み直さない）
    ApplyPendingChanges;
end;

procedure TCListView.NavigateToExistingParent;
var
  P, ParentPath: string;
begin
  P := ExcludeTrailingPathDelimiter(Root);
  while P <> '' do
  begin
    ParentPath := ExcludeTrailingPathDelimiter(ExtractFileDir(P));
    if (ParentPath = '') or SameText(ParentPath, P) then
    begin
      // これ以上遡れない（ドライブごと消えた等）
      P := '';
      Break;
    end;
    P := ParentPath;
    if DirectoryExists(P) then Break;
  end;

  if P <> '' then
    NavigateTo(IncludeTrailingPathDelimiter(P));
end;

procedure TCListView.SelectNewItemsOnNextRefresh;
begin
  FSelectNewItems := True;
end;

function TCListView.GetStatusNotifier: TCStatusNotifier;
begin
  if FStatusNotifier = nil then FStatusNotifier := TCStatusNotifier.Create;
  Result := FStatusNotifier;
end;

function TCListView.GetStatusMessage: string;
begin
  if SelectedCount > 0 then
    Result := Format(sStbSelItems, [SelectedCount])
  else
    Result := Format(sStbItems, [EntCount]);
end;

procedure TCListView.NotifyFolderChanged;
var
  Links: array of TNotifyEvent;
  I: Integer;
begin
  if Assigned(FOnFolderChanged) then
    FOnFolderChanged(Self);
  if FStatusNotifier <> nil then FStatusNotifier.Notify(Self);   // TCStatusBar へ
  // 受け手の中で AddFolderLink・RemoveFolderLink が呼ばれても大丈夫なように、写しに対して呼ぶ
  Links := Copy(FFolderLinks);
  for I := 0 to High(Links) do
    Links[I](Self);
end;

procedure TCListView.AddFolderLink(AEvent: TNotifyEvent);
var
  I: Integer;
begin
  if not Assigned(AEvent) then Exit;
  for I := 0 to High(FFolderLinks) do
    if CompareMem(@FFolderLinks[I], @AEvent, SizeOf(TNotifyEvent)) then Exit;   // 同じものは 1 つだけ
  SetLength(FFolderLinks, Length(FFolderLinks) + 1);
  FFolderLinks[High(FFolderLinks)] := AEvent;
end;

procedure TCListView.RemoveFolderLink(AEvent: TNotifyEvent);
var
  I, J: Integer;
begin
  for I := 0 to High(FFolderLinks) do
    if CompareMem(@FFolderLinks[I], @AEvent, SizeOf(TNotifyEvent)) then
    begin
      for J := I to High(FFolderLinks) - 1 do
        FFolderLinks[J] := FFolderLinks[J + 1];
      SetLength(FFolderLinks, Length(FFolderLinks) - 1);
      Exit;
    end;
end;

// ---------------------------------------------------------------
// 仮想表示の行（FEnts）。TListItem は持たず、見える行だけ DoGetOwnerData で文字列にする
// ---------------------------------------------------------------

function TCListView.EntCount: Integer;
begin
  CheckRootChange;
  // 基底が行を足し終えたのに、まだ一覧（Items.Count）に反映していなければ、ここで反映する。
  // ただし並べ替えの予約中は反映しない（並べ替えてから初めて表示する。並べ替え前の順で一度見せると、ちらつく）
  if (not FEntsFinal) and (FCount > 0) and (not FResultsMode) and (not FSortPending) then LoadPassEnded;
  // 基底が一覧を空にしたとき（Clear）は、Items.Count だけが 0 になる。行の数を合わせる
  if FEntsFinal and (Items.Count < FCount) then FCount := Items.Count;
  Result := FCount;
end;

function TCListView.EntPath(I: Integer): string;
begin
  Result := '';
  if (I < 0) or (I >= EntCount) then Exit;
  if FEnts[I].Path <> '' then
    Result := FEnts[I].Path
  else
    Result := IncludeTrailingPathDelimiter(Root) + FEnts[I].Name;
end;

// 列の文字列（0 = 名前、1 = サイズ、2 = 種類、3 = 更新日時、4 = フォルダー（検索結果））
function TCListView.EntCellOf(const E: TCEnt; ACol: Integer): string;
var
  IsDir: Boolean;
begin
  Result := '';
  IsDir := (E.Attr and faDirectory) <> 0;
  case ACol of
    0: Result := E.Name;
    1: if not IsDir then
       begin
         if Assigned(FSizeFunc) and (Columns.Count > 1) then
           Result := FSizeFunc(E.Size, TCShellColumnPeek(Columns[1]).GetSizeFormat)
         else
           Result := IntToStr(E.Size);
       end;
    2: if IsDir then Result := sLvFolderType else Result := ExtractFileExt(E.Name);
    3: Result := E.Date;
    4: if E.Path <> '' then Result := ExcludeTrailingPathDelimiter(ExtractFilePath(E.Path));
  end;
end;

function TCListView.EntCell(I, ACol: Integer): string;
begin
  Result := EntCellOf(FEnts[I], ACol);
end;

// 行のアイコン番号（見えるときに初めて取り、覚えておく）
function TCListView.EntIconIndex(I: Integer): Integer;
var
  Large: Boolean;
  K: Integer;
begin
  Result := -1;
  if not UseBuiltInIcons then Exit;
  Large := ViewStyle = vsIcon;
  if Large then
  begin
    if LargeImages <> nil then Exit;
  end
  else if SmallImages <> nil then Exit;
  if Large <> FImgLarge then
  begin
    for K := 0 to FCount - 1 do FEnts[K].Img := -2;
    FImgLarge := Large;
  end;
  if FEnts[I].Img = -2 then
    FEnts[I].Img := CSysIconIndex(Self, EntPath(I), FEnts[I].Attr, Large);
  Result := FEnts[I].Img;
end;

// 基底（LCL）がフォルダーを変えるときは、こちらの Root を通らない（木との連動など）。
// 行がほかのフォルダーのものになっていたら、前の行を捨てる
procedure TCListView.CheckRootChange;
var
  R: string;
begin
  R := inherited Root;
  if R = FEntsRoot then Exit;
  FEntsRoot := R;
  if FResultsMode then Exit;
  ClearEnts;
  FEntsFinal := False;
  if OwnerData and (Items.Count <> 0) then Items.Count := 0;
end;

function TCListView.GetRootEx: string;
begin
  Result := inherited Root;
end;

// フォルダーを変えるとき、溜めてある行（並べ替え待ちで、まだ表示していない前の読み込みの分も）を先に捨てる。
// これがないと、並べ替え待ちの間に別のフォルダーへ移ったとき、前のフォルダーの行が残ったり混ざったりする
procedure TCListView.SetRootEx(const AValue: string);
begin
  if AValue = inherited Root then Exit;
  if not FResultsMode then
  begin
    ClearEnts;
    FEntsFinal := False;
    if OwnerData and (Items.Count <> 0) then Items.Count := 0;
  end;
  inherited Root := AValue;
end;

procedure TCListView.ClearEnts;
begin
  FEnts := nil;
  FCount := 0;
end;

// 位置 APos に空きを作る（後ろをずらす。行は文字列を持つが、位置を動かすだけなので参照の数は変わらない）
procedure TCListView.EntOpenSlot(APos: Integer);
begin
  if FCount >= Length(FEnts) then
    SetLength(FEnts, FCount + FCount div 2 + 256);
  if APos < FCount then
    Move(FEnts[APos], FEnts[APos + 1], (FCount - APos) * SizeOf(TCEnt));
  FillChar(FEnts[APos], SizeOf(TCEnt), 0);
  Inc(FCount);
end;

// 削除予定（Flags の 4）の行を詰める
procedure TCListView.CompactEnts;
var
  I, J: Integer;
begin
  J := 0;
  for I := 0 to FCount - 1 do
  begin
    if (FEnts[I].Flags and 4) <> 0 then
    begin
      Finalize(FEnts[I]);
      FillChar(FEnts[I], SizeOf(TCEnt), 0);
    end
    else
    begin
      if J <> I then
      begin
        Move(FEnts[I], FEnts[J], SizeOf(TCEnt));
        FillChar(FEnts[I], SizeOf(TCEnt), 0);
      end;
      Inc(J);
    end;
  end;
  FCount := J;
end;

// 並べ替えの結果（AOrd[新しい位置] = 古い位置）に、行を並べ直す
procedure TCListView.ReorderEnts(const AOrd: array of Integer);
var
  NewArr: array of TCEnt;
  I: Integer;
begin
  NewArr := nil;
  SetLength(NewArr, Length(FEnts));
  for I := 0 to FCount - 1 do
    Move(FEnts[AOrd[I]], NewArr[I], SizeOf(TCEnt));
  // 中身は NewArr に移したので、古い配列は参照を数えずに空にする
  FillChar(FEnts[0], FCount * SizeOf(TCEnt), 0);
  FEnts := NewArr;
end;

procedure TCListView.SetEntCount(N: Integer);
begin
  FCount := N;
  Items.Count := N;
end;

// 基底の読み込み（行を足す処理）が終わったとき：行の数を一覧に反映する
procedure TCListView.LoadPassEnded;
begin
  if FEntsFinal or (FCount = 0) or FResultsMode then Exit;
  FEntsFinal := True;
  EnsureSysImages;
  Items.Count := FCount;
  FSelectionDirty := True;
end;

// システムのイメージリストを、一覧に設定しておく（描き始めてから設定すると、最初の行の絵が出ない）
procedure TCListView.EnsureSysImages;
var
  Large: Boolean;
begin
  if not UseBuiltInIcons then Exit;
  Large := ViewStyle = vsIcon;
  if Large then
  begin
    if LargeImages <> nil then Exit;
  end
  else if SmallImages <> nil then Exit;
  CSysIconIndex(Self, 'x.txt', 0, Large);
end;

function TCListView.IndexOfPath(const APath: string): Integer;
var
  I, N: Integer;
  Nm: string;
begin
  Result := -1;
  N := EntCount;
  if FResultsMode then
  begin
    for I := 0 to N - 1 do
      if SameText(FEnts[I].Path, ExcludeTrailingPathDelimiter(APath)) then Exit(I);
  end
  else
  begin
    Nm := ExtractFileName(ExcludeTrailingPathDelimiter(APath));
    for I := 0 to N - 1 do
      if SameText(FEnts[I].Name, Nm) then Exit(I);
  end;
end;

// 座標にある行の番号（なければ -1）
function TCListView.IndexAtPos(X, Y: Integer): Integer;
var
  It: TListItem;
begin
  Result := -1;
  It := GetItemAt(X, Y);
  if It <> nil then Result := It.Index;
end;

// 次の選択行の番号（AFrom = -1 で最初。なければ -1）
function TCListView.SelNext(AFrom: Integer): Integer;
begin
  Result := -1;
  if not HandleAllocated then Exit;
  Result := Integer(SendMessage(Handle, LVM_GETNEXTITEM, WPARAM(PtrInt(AFrom)), LPARAM(LVNI_SELECTED)));
end;

function TCListView.IsSelIdx(I: Integer): Boolean;
begin
  Result := HandleAllocated and
    ((SendMessage(Handle, LVM_GETITEMSTATE, WPARAM(PtrInt(I)), LPARAM(LVIS_SELECTED)) and LVIS_SELECTED) <> 0);
end;

// 行の状態（選択・フォーカス）を設定する（I = -1 で全行）
procedure TCListView.SetItemState(I: Integer; AMask, AState: UINT);
var
  Li: LV_ITEM;
begin
  if not HandleAllocated then Exit;
  Li := Default(LV_ITEM);
  Li.stateMask := AMask;
  Li.state := AState;
  SendMessage(Handle, LVM_SETITEMSTATE, WPARAM(PtrInt(I)), LPARAM(@Li));
end;

function TCListView.FocusIdx: Integer;
begin
  Result := -1;
  if not HandleAllocated then Exit;
  Result := Integer(SendMessage(Handle, LVM_GETNEXTITEM, WPARAM(PtrInt(-1)), LPARAM(LVNI_FOCUSED)));
end;

function TCListView.SelectedCount: Integer;
begin
  Result := 0;
  if HandleAllocated then
    Result := Integer(SendMessage(Handle, LVM_GETSELECTEDCOUNT, 0, 0));
end;

// その行だけを選択して、フォーカスする
procedure TCListView.SelectOnly(I: Integer);
begin
  SetItemState(-1, LVIS_SELECTED, 0);
  SetItemState(I, LVIS_SELECTED or LVIS_FOCUSED, LVIS_SELECTED or LVIS_FOCUSED);
end;

procedure TCListView.EnsureVisibleIdx(I: Integer);
begin
  if HandleAllocated and (I >= 0) then
    SendMessage(Handle, LVM_ENSUREVISIBLE, WPARAM(PtrInt(I)), LPARAM(0));
end;

// 行を動かす前に、選択・フォーカスの行に印を付ける（行の移動に付いていく）
procedure TCListView.MarkSelection;
var
  I, N: Integer;
begin
  N := EntCount;
  for I := 0 to N - 1 do FEnts[I].Flags := FEnts[I].Flags and 4;   // 削除予定（4）は残す
  I := SelNext(-1);
  while (I >= 0) and (I < N) do
  begin
    FEnts[I].Flags := FEnts[I].Flags or 1;
    I := SelNext(I);
  end;
  I := FocusIdx;
  if (I >= 0) and (I < N) then FEnts[I].Flags := FEnts[I].Flags or 2;
end;

// 印を付けた行を、動かしたあとの位置で選択・フォーカスし直す（選択変更の知らせは出さない）
procedure TCListView.RestoreSelection;
var
  I, N: Integer;
  WasDirty: Boolean;
begin
  WasDirty := FSelectionDirty;
  N := EntCount;
  SetItemState(-1, LVIS_SELECTED, 0);
  for I := 0 to N - 1 do
  begin
    if (FEnts[I].Flags and 1) <> 0 then SetItemState(I, LVIS_SELECTED, LVIS_SELECTED);
    if (FEnts[I].Flags and 2) <> 0 then SetItemState(I, LVIS_FOCUSED, LVIS_FOCUSED);
    FEnts[I].Flags := 0;
  end;
  FSelectionDirty := WasDirty;
end;

// 行の中身を渡す（仮想表示。画面に見える行だけ呼ばれる）
procedure TCListView.DoGetOwnerData(Item: TListItem);
var
  I: Integer;
begin
  I := Item.Index;
  if (I < 0) or (I >= EntCount) then Exit;
  Item.Caption := FEnts[I].Name;
  Item.SubItems.Add(EntCell(I, 1));
  Item.SubItems.Add(EntCell(I, 2));
  Item.SubItems.Add(EntCell(I, 3));
  if FResultsMode then Item.SubItems.Add(EntCell(I, 4));
  Item.ImageIndex := EntIconIndex(I);
end;

function TCListView.DoOwnerDataStateChange(AStartIndex, AEndIndex: Integer; AOldState,
  ANewState: TListItemStates): Boolean;
begin
  // 範囲選択（Shift・Ctrl+A など）は、行ごとの DoSelectItem では届かない
  FSelectionDirty := True;
  Result := inherited DoOwnerDataStateChange(AStartIndex, AEndIndex, AOldState, ANewState);
end;

// 文字を打って項目を探す（エクスプローラーと同じ：名前の先頭が一致する行へ）
function TCListView.DoOwnerDataFind(AFind: TItemFind; const AFindString: string;
  const AFindPosition: TPoint; AFindData: Pointer; AStartIndex: Integer;
  ADirection: TSearchDirection; AWrap: Boolean): Integer;
var
  N, K, J, SL: Integer;
begin
  Result := -1;
  N := EntCount;
  if (N = 0) or (AFindString = '') then Exit;
  if not (AFind in [ifPartialString, ifExactString]) then Exit;
  if AStartIndex < 0 then AStartIndex := 0;
  SL := UTF8Length(AFindString);
  for K := 0 to N - 1 do
  begin
    J := AStartIndex + K;
    if J >= N then
    begin
      if not AWrap then Break;
      J := J - N;
    end;
    if AFind = ifExactString then
    begin
      if UTF8CompareText(FEnts[J].Name, AFindString) = 0 then Exit(J);
    end
    else if UTF8CompareText(UTF8Copy(FEnts[J].Name, 1, SL), AFindString) = 0 then
      Exit(J);
  end;
end;

procedure TCListView.CheckStateChanged;
begin
  if [csDesigning, csDestroying] * ComponentState <> [] then Exit;

  // 1. フォルダー変更（末尾の区切り文字の有無は同一とみなす）
  if not SameText(ExcludeTrailingPathDelimiter(Root), ExcludeTrailingPathDelimiter(FLastRoot)) then
  begin
    FLastRoot := Root;
    // ツリーなどで、外から Root が変わった：検索結果の表示は終わり（中身は、基底が読み直し済み）
    if FResultsMode then LeaveResultsMode;
    RecordHistory(Root);
    FSelectionDirty := True; // フォルダーが変われば選択も変わる
    // 監視対象を新しいフォルダーに付け替える
    FNotifyTimer.Enabled := False;
    RegisterFolderNotify;
    NotifyFolderChanged;
  end;

  // 2. 表示形式の変更（アイコンの大きさが変わるため、表示を作り直す）
  if ViewStyle <> FLastViewStyle then
  begin
    FLastViewStyle := ViewStyle;
    Application.QueueAsyncCall(@DoAsyncRefresh, 0);
    if (ViewStyle = vsReport) and not FColumnResizePending then
    begin
      FColumnResizePending := True;
      Application.QueueAsyncCall(@DoAsyncColumnResize, 0);
    end;
  end;

  // 3. 選択変更（行ごとの通知が届かない変化は、選択数の違いで補う）
  if SelectedCount <> FLastSelCount then
  begin
    FLastSelCount := SelectedCount;
    FSelectionDirty := True;
  end;
  if FSelectionDirty then
  begin
    FSelectionDirty := False;
    if Assigned(FOnSelectionChanged) then
      FOnSelectionChanged(Self);
    if FStatusNotifier <> nil then FStatusNotifier.Notify(Self);   // TCStatusBar へ
  end;
end;

procedure TCListView.InternalAppIdle({%H-}Sender: TObject; var {%H-}Done: Boolean);
begin
  CheckStateChanged;
  // Done は変更しない（他の OnIdle ハンドラに干渉しないため）
end;

procedure TCListView.DoSelectItem(AItem: TListItem; ASelected: Boolean);
begin
  inherited DoSelectItem(AItem, ASelected);
  // 複数選択時は項目ごとに呼ばれるため、ここではフラグだけ立てる
  FSelectionDirty := True;
end;

function TCListView.NavigateTo(const APath: string): Boolean;
begin
  Result := False;
  if (APath = '') or not DirectoryExists(APath) then Exit;
  if FResultsMode then
  begin
    // 検索結果の表示を終えて、検索したフォルダーの中身に戻る。行き先が同じフォルダーなら、それで終わり
    EndResults;
    if SameText(ExcludeTrailingPathDelimiter(APath), ExcludeTrailingPathDelimiter(Root)) then Exit(True);
  end;
  if SameText(ExcludeTrailingPathDelimiter(APath), ExcludeTrailingPathDelimiter(Root)) then Exit;

  Root := APath;
  Result := True;
  // イベントは CheckStateChanged（アイドル時）で発行する
end;

function TCListView.NavigateUp: Boolean;
var
  Current, ParentPath: string;
begin
  Result := False;
  if Root = '' then Exit;

  Current := ExcludeTrailingPathDelimiter(Root);
  ParentPath := ExtractFileDir(Current);
  // ドライブのルート（C:\ 等）では親がないので何もしない
  if (ParentPath = '') or SameText(ExcludeTrailingPathDelimiter(ParentPath), Current) then Exit;

  Result := NavigateTo(ParentPath);
end;

// ---------------------------------------------------------------
// 戻る・進む
// ---------------------------------------------------------------

procedure TCListView.RecordHistory(const APath: string);
var
  P: string;
begin
  P := ExcludeTrailingPathDelimiter(APath);
  if P = '' then Exit;
  // 戻る・進むによる移動は、位置を移動済みなので追加しない
  if (FHistSkip <> '') and SameText(P, FHistSkip) then
  begin
    FHistSkip := '';
    Exit;
  end;
  FHistSkip := '';
  if (FHistIndex >= 0) and SameText(FHistory[FHistIndex], P) then Exit;
  // 現在位置より後ろ（進む側）は捨てる
  while FHistory.Count > FHistIndex + 1 do
    FHistory.Delete(FHistory.Count - 1);
  FHistory.Add(P);
  while FHistory.Count > FMaxHistory do
    FHistory.Delete(0);
  FHistIndex := FHistory.Count - 1;
end;

function TCListView.HistoryGo(ADelta: Integer): Boolean;
var
  i: Integer;
  P, Cur: string;
begin
  Result := False;
  Cur := ExcludeTrailingPathDelimiter(Root);
  i := FHistIndex + ADelta;
  while (i >= 0) and (i < FHistory.Count) do
  begin
    P := FHistory[i];
    if DirectoryExists(P) and not SameText(P, Cur) then
    begin
      FHistIndex := i;
      FHistSkip := P;
      if FResultsMode then LeaveResultsMode;
      Root := IncludeTrailingPathDelimiter(P);
      Exit(True);
    end;
    // 存在しない（または現在と同じ）フォルダーは履歴から除いて次を探す
    FHistory.Delete(i);
    if ADelta < 0 then
    begin
      Dec(FHistIndex);
      Dec(i);
    end;
  end;
end;

function TCListView.GoBack: Boolean;
begin
  Result := HistoryGo(-1);
end;

function TCListView.GoForward: Boolean;
begin
  Result := HistoryGo(+1);
end;

function TCListView.CanGoBack: Boolean;
begin
  Result := FHistIndex > 0;
end;

function TCListView.CanGoForward: Boolean;
begin
  Result := (FHistIndex >= 0) and (FHistIndex < FHistory.Count - 1);
end;

procedure TCListView.ClearHistory;
begin
  FHistory.Clear;
  FHistIndex := -1;
  FHistSkip := '';
  RecordHistory(Root);
end;

function TCListView.GetHistory(AList: TStrings): Integer;
var
  I, N: Integer;
begin
  AList.Clear;
  N := FHistory.Count;
  for I := N - 1 downto 0 do
    AList.Add(FHistory[I]);
  if (N = 0) or (FHistIndex < 0) then Exit(-1);
  Result := N - 1 - FHistIndex;
end;

function TCListView.GoToHistory(AIndex: Integer; const APath: string): Boolean;
var
  N, Cur: Integer;
  Target: string;
  Step: Integer;
begin
  Result := False;
  N := FHistory.Count;
  Cur := N - 1 - FHistIndex;
  if (FHistIndex < 0) or (AIndex < 0) or (AIndex >= N) or (AIndex = Cur) then Exit;
  Target := FHistory[N - 1 - AIndex];
  if not SameText(ExcludeTrailingPathDelimiter(APath), ExcludeTrailingPathDelimiter(Target)) then Exit;
  // AIndex が大きいほど古い。古い方へは戻る、新しい方へは進む
  if AIndex > Cur then Step := -1 else Step := +1;
  // 途中のフォルダーが消えていれば、HistoryGo が履歴から外して飛ばす。目的のフォルダーに着くか、行き止まりまで
  while not SameText(ExcludeTrailingPathDelimiter(Root), ExcludeTrailingPathDelimiter(Target)) do
    if not HistoryGo(Step) then Break;
  Result := SameText(ExcludeTrailingPathDelimiter(Root), ExcludeTrailingPathDelimiter(Target));
end;

procedure TCListView.SetMaxHistory(AValue: Integer);
begin
  if AValue < 2 then AValue := 2;
  FMaxHistory := AValue;
  while FHistory.Count > FMaxHistory do
  begin
    FHistory.Delete(0);
    if FHistIndex > 0 then Dec(FHistIndex);
  end;
end;

// ---------------------------------------------------------------
// 右クリックメニューへの独自項目
// ---------------------------------------------------------------

procedure TCListView.SetExtraItemMenu(AValue: TPopupMenu);
begin
  if FExtraItemMenu = AValue then Exit;
  if FExtraItemMenu <> nil then FExtraItemMenu.RemoveFreeNotification(Self);
  FExtraItemMenu := AValue;
  if FExtraItemMenu <> nil then FExtraItemMenu.FreeNotification(Self);
end;

procedure TCListView.SetExtraBackgroundMenu(AValue: TPopupMenu);
begin
  if FExtraBackgroundMenu = AValue then Exit;
  if FExtraBackgroundMenu <> nil then FExtraBackgroundMenu.RemoveFreeNotification(Self);
  FExtraBackgroundMenu := AValue;
  if FExtraBackgroundMenu <> nil then FExtraBackgroundMenu.FreeNotification(Self);
end;

procedure TCListView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FExtraItemMenu then FExtraItemMenu := nil;
    if AComponent = FExtraBackgroundMenu then FExtraBackgroundMenu := nil;
  end;
end;

procedure TCListView.GetSelectedPaths(AList: TStrings);
var
  I: Integer;
  Path: string;
begin
  if AList = nil then Exit;
  AList.Clear;
  I := SelNext(-1);
  while I >= 0 do
  begin
    Path := EntPath(I);
    if Path <> '' then
      AList.Add(Path);
    I := SelNext(I);
  end;
end;

// 安全なリサイズ処理（Name列のみ伸縮）
// 列幅の再計算はここで同期的に行わず、QueueAsyncCallで後回しにする。
// （同期的に行うと、Win32ヘッダーコントロールの内部処理と競合し、
//   TSplitterによるライブドラッグ中の外枠リサイズを妨げてしまうため）
procedure TCListView.Resize;
begin
  inherited Resize;

  if (csDesigning in ComponentState) or (Columns.Count < 4) then Exit;
  // 列幅の自動調整は詳細表示のときだけ
  if ViewStyle <> vsReport then Exit;

  // 予約済みなら重ねて予約しない（スクロールバーの出入りで Resize が連発しても1回にまとめる）
  if FColumnResizePending then Exit;
  FColumnResizePending := True;
  Application.QueueAsyncCall(@DoAsyncColumnResize, 0);
end;

procedure TCListView.DoAsyncColumnResize({%H-}Data: PtrInt);
const
  // 列幅の合計を表示幅ちょうどにすると横スクロールバーが出て表示高さが変わり、
  // 再び Resize → 再計算 と循環するため、わずかに余白を残す
  ColumnMargin = 4;
  MinNameWidth = 60;
var
  NewNameWidth, i: Integer;
begin
  FColumnResizePending := False;
  if FInResize or (Columns.Count < 4) then Exit;
  if csDestroying in ComponentState then Exit;
  if ViewStyle <> vsReport then Exit;
  // ユーザーが列幅を手動で変えた後は自動調整しない（エクスプローラーと同じ）
  if FUserSizedColumns then Exit;

  // 前回自動調整した列幅から変わっていれば、ユーザーが手動で変えたとみなす。
  // （列の境界をドラッグ中に横スクロールバーが出入りして Resize が走っても、ここで止まる）
  if FLastColWidths[0] >= 0 then
  begin
    for i := 0 to 3 do
    begin
      if Columns[i].Width <> FLastColWidths[i] then
      begin
        FUserSizedColumns := True;
        Exit;
      end;
    end;
  end;

  FInResize := True;
  try
    // Windows エクスプローラーのファイル名列と同様、
    // 残りスペースをそのまま「名前」列に割り当てる
    NewNameWidth := ClientWidth - (Columns[1].Width + Columns[2].Width + Columns[3].Width) - ColumnMargin;
    if FResultsMode and (Columns.Count > 4) then
      Dec(NewNameWidth, Columns[4].Width);   // 検索結果の表示：5 列目「フォルダー」の分
    if NewNameWidth < MinNameWidth then
      NewNameWidth := MinNameWidth;

    // 値が変わらないときは設定しない（設定自体が再描画・スクロールバー再計算を誘発するため）
    if Columns[0].Width <> NewNameWidth then
      Columns[0].Width := NewNameWidth;

    // 実際に反映された列幅を記録する（次回の手動変更検出用）
    for i := 0 to 3 do
      FLastColWidths[i] := Columns[i].Width;
  finally
    FInResize := False;
  end;
end;

function TCListView.GetAutoFitNameColumn: Boolean;
begin
  Result := not FUserSizedColumns;
end;

procedure TCListView.SetAutoFitNameColumn(AValue: Boolean);
var
  i: Integer;
begin
  FUserSizedColumns := not AValue;
  if AValue then
  begin
    // 記録をリセットして、次の調整を必ず行う
    for i := Low(FLastColWidths) to High(FLastColWidths) do
      FLastColWidths[i] := -1;
    if HandleAllocated and not FColumnResizePending then
    begin
      FColumnResizePending := True;
      Application.QueueAsyncCall(@DoAsyncColumnResize, 0);
    end;
  end;
end;

// Windows API を直接使い、フォルダー・ファイル問わず更新日時（YYYY/MM/DD HH:NN）を一括設定
procedure TCListView.RebuildItemInfo;
var
  W32Data: WIN32_FIND_DATAW; // FindData は TCustomListView のメソッド名と重複するため使わない
  H: HANDLE;
  ItemName: string; // Name は TComponent.Name と重複するため使わない
  Info: TCItemInfo;
  LocalFileTime: TFileTime;
  SystemTime: TSystemTime;
begin
  W32Data := Default(WIN32_FIND_DATAW);
  LocalFileTime := Default(TFileTime);
  SystemTime := Default(TSystemTime);
  FItemInfo.Clear;
  FItemInfoRoot := Root;
  if Root = '' then Exit;

  // 表示中フォルダーを1回だけ列挙する（項目ごとのディスク問い合わせをなくす）
  FItemInfo.Sorted := False;
  H := FindFirstFileW(PWideChar(ShellLongPathW(IncludeTrailingPathDelimiter(Root) + '*')), W32Data);
  if H <> INVALID_HANDLE_VALUE then
  begin
    try
      repeat
        ItemName := String(UnicodeString(PWideChar(@W32Data.cFileName[0])));
        if (ItemName = '.') or (ItemName = '..') then Continue;
        Info := TCItemInfo.Create;
        Info.IsDir := (W32Data.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) <> 0;
        if FileTimeToLocalFileTime(W32Data.ftLastWriteTime, LocalFileTime) and
           FileTimeToSystemTime(LocalFileTime, SystemTime) then
          Info.DateStr := Format('%.4d/%.2d/%.2d %.2d:%.2d',
            [SystemTime.wYear, SystemTime.wMonth, SystemTime.wDay,
             SystemTime.wHour, SystemTime.wMinute])
        else
          Info.DateStr := '';
        FItemInfo.AddObject(ItemName, Info);
      until not FindNextFileW(H, W32Data);
    finally
      Windows.FindClose(H);
    end;
  end;
  // まとめて並べ替えてから、二分探索できる状態にする
  FItemInfo.Sorted := True;
end;

function TCListView.FindItemInfo(const AName: string): TObject;
var
  Idx: Integer;
begin
  Result := nil;
  if not SameText(ExcludeTrailingPathDelimiter(FItemInfoRoot), ExcludeTrailingPathDelimiter(Root)) then
    RebuildItemInfo;
  Idx := FItemInfo.IndexOf(AName);
  if Idx >= 0 then
    Result := FItemInfo.Objects[Idx];
end;

procedure TCListView.PopulateFileDateTimes;
var
  I, N, Idx: Integer;
begin
  RebuildItemInfo;
  N := EntCount;
  for I := 0 to N - 1 do
  begin
    // RebuildItemInfo をこの前に呼んだので、今のフォルダーかの確認は要らない
    Idx := FItemInfo.IndexOf(FEnts[I].Name);
    if Idx >= 0 then
      FEnts[I].Date := TCItemInfo(FItemInfo.Objects[Idx]).DateStr;
  end;
  Repaint;
end;

// 新規フォルダー作成の実装
function TCListView.CreateNewFolderInRoot: string;
var
  NewPath: string;
  Counter: Integer;
begin
  Result := '';
  if Root = '' then Exit;

  NewPath := IncludeTrailingPathDelimiter(Root) + '新しいフォルダー';
  if DirectoryExists(NewPath) then
  begin
    Counter := 2;
    repeat
      NewPath := IncludeTrailingPathDelimiter(Root) + Format('新しいフォルダー (%d)', [Counter]);
      Inc(Counter);
    until not DirectoryExists(NewPath);
  end;

  if CreateDir(NewPath) then
    Result := NewPath;
end;

// 新規ファイル作成の実装
function TCListView.CreateNewFileInRoot(const AExtension: string): string;
var
  NewPath: string;
  Counter: Integer;
  F: TextFile;
begin
  Result := '';
  if Root = '' then Exit;

  NewPath := IncludeTrailingPathDelimiter(Root) + '新規テキスト ドキュメント' + AExtension;
  if FileExists(NewPath) then
  begin
    Counter := 2;
    repeat
      NewPath := IncludeTrailingPathDelimiter(Root) + Format('新規テキスト ドキュメント (%d)%s', [Counter, AExtension]);
      Inc(Counter);
    until not FileExists(NewPath);
  end;

  try
    AssignFile(F, NewPath);
    Rewrite(F);
    CloseFile(F);
    Result := NewPath;
  except
    Result := '';
  end;
end;

procedure TCListView.FocusAndRenamePath(const APath: string);
var
  I: Integer;
begin
  if APath = '' then Exit;

  DoAsyncRefresh(0);

  I := IndexOfPath(APath);
  if I >= 0 then
  begin
    BeginEditAt(I);
  end;
end;

// エクスプローラー基準のソート
// 鍵どうしの比べ（フォルダーが先／自然順／同じ値なら名前／昇順・降順）
function TCListView.CompareKeys(const K1, K2: TCSortKey): Integer;
begin
  if K1.IsDir and not K2.IsDir then
    Exit(-1);
  if not K1.IsDir and K2.IsDir then
    Exit(1);
  Result := StrCmpLogicalW(PWideChar(K1.Key), PWideChar(K2.Key));
  if (Result = 0) and (FSortColumn <> 0) then
    Result := StrCmpLogicalW(PWideChar(K1.Name), PWideChar(K2.Name));
  if not FSortAscending then
    Result := -Result;
end;





procedure TCListView.FillSortKeyOf(const E: TCEnt; var AKey: TCSortKey);
begin
  AKey.IsDir := (E.Attr and faDirectory) <> 0;
  AKey.Name := UnicodeString(E.Name);
  if FSortColumn = 0 then
    AKey.Key := AKey.Name
  else if FSortColumn <= 4 then
    AKey.Key := UnicodeString(EntCellOf(E, FSortColumn))
  else
    AKey.Key := '';
end;

procedure TCListView.FillSortKey(AIdx: Integer; var AKey: TCSortKey);
begin
  FillSortKeyOf(FEnts[AIdx], AKey);
end;

// 鍵の順（CompareKeys）で、行の番号の並びを作る（併合整列。同じ値の順は変わらない）
procedure TCListView.SortOrder(var AOrd: array of Integer);
var
  Tmp: array of Integer;

  procedure Rec(Lo, Hi: Integer);
  var
    Mid, I, J, K: Integer;
  begin
    if Hi <= Lo then Exit;
    Mid := (Lo + Hi) div 2;
    Rec(Lo, Mid);
    Rec(Mid + 1, Hi);
    I := Lo;
    J := Mid + 1;
    K := Lo;
    while (I <= Mid) and (J <= Hi) do
    begin
      if CompareKeys(FSortKeys[AOrd[I]], FSortKeys[AOrd[J]]) <= 0 then
      begin
        Tmp[K] := AOrd[I];
        Inc(I);
      end
      else
      begin
        Tmp[K] := AOrd[J];
        Inc(J);
      end;
      Inc(K);
    end;
    while I <= Mid do begin Tmp[K] := AOrd[I]; Inc(I); Inc(K); end;
    while J <= Hi do begin Tmp[K] := AOrd[J]; Inc(J); Inc(K); end;
    for K := Lo to Hi do AOrd[K] := Tmp[K];
  end;

begin
  Tmp := nil;
  SetLength(Tmp, Length(AOrd));
  if Length(AOrd) > 1 then Rec(0, High(AOrd));
end;

procedure TCListView.ApplySort;
var
  N, I: Integer;
  Ordered: Boolean;
  Ord: array of Integer;
begin
  FSortDirty := False;
  N := EntCount;
  if N < 2 then Exit;
  Ord := nil;
  SetLength(FSortKeys, N);
  try
    // 1. 鍵を 1 回だけ作る
    for I := 0 to N - 1 do
      FillSortKey(I, FSortKeys[I]);
    // 2. すでに順序どおりなら、並べ替えない
    Ordered := True;
    for I := 1 to N - 1 do
      if CompareKeys(FSortKeys[I - 1], FSortKeys[I]) > 0 then
      begin
        Ordered := False;
        Break;
      end;
    if Ordered then Exit;
    // 3. 並べ替え：選択・フォーカスの行は、並べ替えのあとも同じ行に付け直す
    SetLength(Ord, N);
    for I := 0 to N - 1 do Ord[I] := I;
    SortOrder(Ord);
    MarkSelection;
    ReorderEnts(Ord);
    RestoreSelection;
    Repaint;
  finally
    FSortKeys := nil;
  end;
end;

procedure TCListView.DoAddItemHandler({%H-}Sender: TObject; const {%H-}APath: string; const AItem: TRawByteSearchRec; var CanAdd: Boolean);
begin
  // 基底には項目（TListItem）を作らせず、行（FEnts）に溜める。基底の読み込みが終わったら（EntCount か DoAsyncSort で）LoadPassEnded が一覧に反映する
  CanAdd := False;
  CheckRootChange;
  if FEntsFinal then
  begin
    // 前の読み込みの続きではなく、新しい読み込みの最初の 1 件
    ClearEnts;
    FEntsFinal := False;
  end;
  if FCount >= Length(FEnts) then
    SetLength(FEnts, FCount + FCount div 2 + 256);
  with FEnts[FCount] do
  begin
    Name := string(AItem.Name);
    Path := '';
    Date := '';
    Size := AItem.Size;
    Attr := AItem.Attr;
    Img := -2;
    Flags := 0;
  end;
  Inc(FCount);
  // 項目ごとに予約すると件数分だけ並べ替えが走るため、1回にまとめる
  FSortDirty := True;   // 予約済みでも立てる（ほかの処理が並べ替えを済ませたあとに足された項目も、予約された側が並べ替える）
  if FSortPending then Exit;
  FSortPending := True;
  Application.QueueAsyncCall(@DoAsyncSort, 0);
end;

procedure TCListView.DoAsyncSort({%H-}Data: PtrInt);
begin
  if csDestroying in ComponentState then
  begin
    FSortPending := False;
    Exit;
  end;
  // 予約中（FSortPending）は一覧に反映されない。日時を入れて並べ替えたあとで、初めて表示する
  try
    // 先に ApplySort が済んでいれば（DoAsyncRefresh など）、同じ処理を重ねない
    if FSortDirty then
    begin
      if not FResultsMode then PopulateFileDateTimes;
      ApplySort;
    end;
  finally
    FSortPending := False;
  end;
  EntCount;   // 読み込みの結果を一覧に反映する
end;

procedure TCListView.DoColumnClick({%H-}Sender: TObject; AColumn: TListColumn);
begin
  if FSortColumn = AColumn.Index then
    FSortAscending := not FSortAscending
  else
  begin
    FSortColumn := AColumn.Index;
    FSortAscending := True;
  end;

  ApplySort;
end;

function TCListView.GetPIDLFromPath(const APath: string): PItemIDList;
var
  DesktopFolder: IShellFolder;
  Eaten, Attr: ULONG;
  WidePath: WideString;
begin
  Result := nil;
  Attr := 0;
  if Succeeded(SHGetDesktopFolder(DesktopFolder)) then
  begin
    WidePath := WideString(APath);
    DesktopFolder.ParseDisplayName(0, nil, PWideChar(WidePath), Eaten, Result, Attr);
  end;
end;

function TCListView.PerformFileOperation(AOp: UINT; const ASource, ADest: string;
  AAllowUndo: Boolean): Boolean;
var
  ShOp: SHFILEOPSTRUCTW;
  SourceBuf, DestBuf: WideString;
begin
  ShOp := Default(SHFILEOPSTRUCTW);

  SourceBuf := WideString(ASource + #0#0);
  DestBuf := WideString(ADest + #0#0);

  ShOp.Wnd := Handle;
  ShOp.wFunc := AOp;
  ShOp.pFrom := PWideChar(SourceBuf);
  if ADest <> '' then
    ShOp.pTo := PWideChar(DestBuf);

  // AAllowUndo = False（完全削除）でも、確認ダイアログは表示される
  if AAllowUndo then
    ShOp.fFlags := FOF_ALLOWUNDO or FOF_RENAMEONCOLLISION
  else
    ShOp.fFlags := FOF_RENAMEONCOLLISION;

  Result := (SHFileOperationW(@ShOp) = 0) and (not ShOp.fAnyOperationsAborted);
end;

function TCListView.GetSelectedFilePath: string;
begin
  Result := EntPath(SelNext(-1));
end;

procedure TCListView.DblClick;
var
  Pt: TPoint;
  TargetIdx: Integer;
  Path: string;
  Res: PtrInt;
begin
  // プログラム側で OnDblClick が設定されている場合は、そちらを優先する
  // （既定のファイル起動／フォルダー移動処理は行わない）
  if Assigned(OnDblClick) then
  begin
    inherited DblClick;
    Exit;
  end;

  TargetIdx := FocusIdx;

  if TargetIdx < 0 then
  begin
    Pt := ScreenToClient(Mouse.CursorPos);
    TargetIdx := IndexAtPos(Pt.X, Pt.Y);
  end;

  if TargetIdx >= 0 then
  begin
    Path := EntPath(TargetIdx);
    if Path <> '' then
    begin
      if DirectoryExists(Path) then
      begin
        NavigateTo(Path);
      end
      else if FileExists(Path) then
      begin
        Res := PtrInt(ShellExecuteW(0, 'open', PWideChar(UnicodeString(Path)), nil, nil, SW_SHOWNORMAL));
        if Res <= 32 then
        begin
          ShowMessage(sLvErrOpen + IntToStr(Res));
        end;
      end;
    end;
  end;

  inherited DblClick;
end;

procedure TCListView.RenameSelectedFile;
var
  I: Integer;
begin
  I := SelNext(-1);
  if I >= 0 then BeginEditAt(I);
end;

// 名前の編集を始める。LCL の編集（EditCaption）は、使い回しの 1 項目と選択の記憶に頼るため、
// 仮想表示では別の行が編集されてしまう。Windows のリストビューの編集（LVM_EDITLABEL）を、行番号で直接使う
procedure TCListView.BeginEditAt(I: Integer);
begin
  if (I < 0) or (I >= EntCount) or not HandleAllocated then Exit;
  SelectOnly(I);
  EnsureVisibleIdx(I);
  SetWindowLongPtrW(Handle, GWL_STYLE, GetWindowLongPtrW(Handle, GWL_STYLE) or LVS_EDITLABELS);
  if not Focused then SetFocus;
  SendMessage(Handle, LVM_EDITLABELW, WPARAM(I), 0);
end;

procedure TCListView.InternalOnEdited({%H-}Sender: TObject; Item: TListItem; var S: string);
begin
  ReadOnly := True;
  if (Item = nil) or (S = '') then Exit;
  EditedAt(Item.Index, S);
end;

// 行 I の名前が S に編集された
procedure TCListView.EditedAt(I: Integer; var S: string);
var
  OldPath, NewPath, OldName: string;
  Job: TListRenameJob;
begin
  if (S = '') or (I < 0) or (I >= EntCount) then Exit;
  OldName := FEnts[I].Name;

  if ContainsInvalidChar(S) then
  begin
    ShowMessage(sLvErrBadChars + sLineBreak + '\ / : * ? " < > |');
    S := OldName;
    Exit;
  end;

  // 変更前のパスは表示名ではなく、行が持つ実際のパスから取得する。
  // 変更後のパスも実ファイル名を元に組み立てる（この時点では、行の名前はまだ変更前の表示名）。
  OldPath := EntPath(I);
  if OldPath = '' then Exit;

  NewPath := BuildRenamedPath(OldPath, OldName, S);

  if NewPath <> ExcludeTrailingPathDelimiter(OldPath) then
  begin
    // 新しい名前をすぐ表示に反映する（シェルでの変更・通知による更新は、このあと）
    FEnts[I].Name := S;
    FEnts[I].Img := -2;
    Repaint;
    // シェル経由で名前を変更する（使用中などで失敗した場合は、シェルが理由を表示する）。
    // 名前の編集終了処理と競合しないよう、非同期で行う
    Job := TListRenameJob.Create;
    Job.OldPath := ExcludeTrailingPathDelimiter(OldPath);
    Job.NewName := ExtractFileName(NewPath);
    Application.QueueAsyncCall(@DoAsyncRename, PtrInt(Job));
  end;
end;

const
  // 「表示」「並べ替え」メニューのコマンド数（表示 4 ＋ 並べ替えの列 4 ＋ 昇順・降順 2）
  CViewSortMenuCount = 10;

procedure TCListView.AddViewSortMenus(AMenu: HMENU; ABaseID: UINT);
const
  ViewStyles: array[0..3] of TViewStyle = (vsIcon, vsSmallIcon, vsList, vsReport);
var
  ViewCaptions, SortCaptions: array[0..3] of string;   { 言語に合わせた表示名（実行時に resourcestring で埋める） }
  SubView, SubSort: HMENU;
  i: Integer;
  Flags: UINT;
begin
  ViewCaptions[0] := sLvViewLarge;
  ViewCaptions[1] := sLvViewSmall;
  ViewCaptions[2] := sLvViewList;
  ViewCaptions[3] := sLvViewDetail;
  SortCaptions[0] := sLvSortName;
  SortCaptions[1] := sLvSortSize;
  SortCaptions[2] := sLvSortType;
  SortCaptions[3] := sLvSortDate;
  SubView := CreatePopupMenu;
  for i := 0 to 3 do
  begin
    Flags := MF_STRING;
    if ViewStyle = ViewStyles[i] then Flags := Flags or MF_CHECKED;
    AppendMenuW(SubView, Flags, ABaseID + UINT(i), PWideChar(UTF8ToUTF16(ViewCaptions[i])));
  end;

  SubSort := CreatePopupMenu;
  for i := 0 to 3 do
  begin
    Flags := MF_STRING;
    if FSortColumn = i then Flags := Flags or MF_CHECKED;
    AppendMenuW(SubSort, Flags, ABaseID + 4 + UINT(i), PWideChar(UTF8ToUTF16(SortCaptions[i])));
  end;
  AppendMenuW(SubSort, MF_SEPARATOR, 0, nil);
  Flags := MF_STRING;
  if FSortAscending then Flags := Flags or MF_CHECKED;
  AppendMenuW(SubSort, Flags, ABaseID + 8, PWideChar(UTF8ToUTF16(sLvSortAsc)));
  Flags := MF_STRING;
  if not FSortAscending then Flags := Flags or MF_CHECKED;
  AppendMenuW(SubSort, Flags, ABaseID + 9, PWideChar(UTF8ToUTF16(sLvSortDesc)));

  // 先頭に挿入：表示、並べ替え、区切り線
  InsertMenuW(AMenu, 0, MF_BYPOSITION or MF_POPUP, PtrUInt(SubView), PWideChar(UTF8ToUTF16(sLvMenuView)));
  InsertMenuW(AMenu, 1, MF_BYPOSITION or MF_POPUP, PtrUInt(SubSort), PWideChar(UTF8ToUTF16(sLvMenuSort)));
  InsertMenuW(AMenu, 2, MF_BYPOSITION or MF_SEPARATOR, 0, nil);
end;

procedure TCListView.SetView(AStyle: TViewStyle);
begin
  if ViewStyle = AStyle then Exit;
  ViewStyle := AStyle;
  // 表示の作り直しは CheckStateChanged（アイドル時）で行う
end;




procedure TCListView.LeaveResultsMode;
begin
  if not FResultsMode then Exit;
  FResultsMode := False;
  ClearEnts;
  FEntsFinal := True;
  Items.Count := 0;
  if Columns.Count > 4 then Columns.Delete(4);
  // 通常の表示では、名前の列の幅を、残りの幅に合わせ直す
  if HandleAllocated and not FColumnResizePending and (not FUserSizedColumns) then
  begin
    FLastColWidths[0] := -1;
    FColumnResizePending := True;
    Application.QueueAsyncCall(@DoAsyncColumnResize, 0);
  end;
  FSelectionDirty := True;
end;

procedure TCListView.BeginResults(const AFolder: string);
var
  Col: TListColumn;
begin
  if csDestroying in ComponentState then Exit;
  if not FResultsMode then
  begin
    // 直前に Root を変えていて、まだ検出されていないと、あとで「外から Root が変わった」と見なされて、
    // 結果の表示が終わってしまう。先に、今の状態を検出しておく
    CheckStateChanged;
    // フォルダーの変更の監視を止める（検索結果の表示のあいだは、読み直さない）
    FNotifyTimer.Enabled := False;
    FPendingChanges.Clear;
    FNeedFullRefresh := False;
    UnregisterFolderNotify;
    FResultsMode := True;
    Col := Columns.Add;
    Col.Caption := sLvColFolder;
    Col.Width := 300;
    Col.AutoSize := False;
    Col.Alignment := taLeftJustify;
  end;
  FResultFolder := AFolder;
  ClearEnts;
  FEntsFinal := True;
  Items.Count := 0;
  // 並べ替えは、名前の昇順にする
  FSortColumn := 0;
  FSortAscending := True;
  FSelectionDirty := True;
  // 名前の列の幅を、5 列目の分だけ狭める
  if HandleAllocated and not FColumnResizePending and (not FUserSizedColumns) then
  begin
    FLastColWidths[0] := -1;
    FColumnResizePending := True;
    Application.QueueAsyncCall(@DoAsyncColumnResize, 0);
  end;
end;

procedure TCListView.AddResult(const APath: string);
var
  L: TStringList;
begin
  if not FResultsMode then Exit;
  L := TStringList.Create;
  try
    L.Add(APath);
    AddResults(L);
  finally
    L.Free;
  end;
end;

procedure TCListView.AddResults(AList: TStrings);
var
  I: Integer;
  P: string;
  FD: WIN32_FIND_DATAW;
  H: HANDLE;
  E: TCEnt;
begin
  if (not FResultsMode) or (AList = nil) then Exit;
  for I := 0 to AList.Count - 1 do
  begin
    P := ExcludeTrailingPathDelimiter(AList[I]);
    if P = '' then Continue;
    // ファイルの情報を取る（ないパス・読めないパスは飛ばす）
    FD := Default(WIN32_FIND_DATAW);
    H := FindFirstFileW(PWideChar(ShellLongPathW(P)), FD);
    if H = INVALID_HANDLE_VALUE then Continue;
    Windows.FindClose(H);
    E := Default(TCEnt);
    E.Name := ExtractFileName(P);
    E.Path := P;
    E.Attr := FD.dwFileAttributes;
    E.Size := (Int64(FD.nFileSizeHigh) shl 32) or FD.nFileSizeLow;
    E.Date := FormatFindDate(FD);
    E.Img := -2;
    EntOpenSlot(FCount);
    FEnts[FCount - 1] := E;
  end;
  FEntsFinal := True;
  Items.Count := FCount;
  // 追加のあと、今の並べ替えの順に直す
  if AList.Count > 0 then ApplySort;
  Repaint;
end;

procedure TCListView.EndResults;
var
  Folder: string;
begin
  if not FResultsMode then Exit;
  Folder := FResultFolder;
  LeaveResultsMode;
  // 検索したフォルダーの中身を読み直す（読み直しの書き方は DoAsyncRefresh と同じ）
  if Folder <> '' then
  begin
    Root := '';
    Root := Folder;
  end;
  PopulateFileDateTimes;
  ApplySort;
  RegisterFolderNotify;
  FLastRoot := Root;
  NotifyFolderChanged;
end;

procedure TCListView.ApplyResultRename(const AOldPath, ANewName: string);
var
  I: Integer;
begin
  I := IndexOfPath(AOldPath);
  if I < 0 then Exit;
  FEnts[I].Path := IncludeTrailingPathDelimiter(ExtractFilePath(FEnts[I].Path)) + ANewName;
  FEnts[I].Name := ANewName;
  FEnts[I].Img := -2;
  Repaint;
end;

// 検索結果の背景の右クリック：「表示」「並べ替え」だけ（「新規作成」「貼り付け」は、置き場所がないので出さない）
procedure TCListView.ShowResultsBackgroundMenu(const APoint: TPoint);
var
  M: HMENU;
  Cmd: UINT;
  ScreenPt: TPoint;
begin
  M := CreatePopupMenu;
  if M = 0 then Exit;
  try
    AddViewSortMenus(M, 1);
    ScreenPt := ClientToScreen(APoint);
    Cmd := UINT(TrackPopupMenu(M, TPM_RETURNCMD or TPM_RIGHTBUTTON, ScreenPt.X, ScreenPt.Y, 0, Handle, nil));
    case Cmd of
      1: SetView(vsIcon);
      2: SetView(vsSmallIcon);
      3: SetView(vsList);
      4: SetView(vsReport);
      5..8: SortBy(Integer(Cmd) - 5, FSortAscending);
      9: SortBy(FSortColumn, True);
      10: SortBy(FSortColumn, False);
    end;
  finally
    DestroyMenu(M);
  end;
end;

procedure TCListView.SortBy(AColumn: Integer; AAscending: Boolean);
begin
  if (AColumn < 0) or (AColumn > 3) then
    if not (FResultsMode and (AColumn = 4)) then Exit;
  FSortColumn := AColumn;
  FSortAscending := AAscending;
  ApplySort;
end;

procedure TCListView.DisplayShellContextMenu(const APath: string; const APoint: TPoint; IsFolderContext: Boolean);
var
  FolderPIDL, FullPIDL, ChildPIDL: PItemIDList;
  DesktopFolder, ParentFolder: IShellFolder;
  ContextMenu: IContextMenu;
  HMenuPopup: HMENU;
  MenuCmd: UINT;
  ScreenPt: TPoint;
  TargetDir, CreatedPath, Verb: string;
  HRes: HRESULT;
  CmdNewFolder, CmdNewFile, CmdPaste: UINT;
  CanPaste: Boolean;
  ExtraItems: TList;
begin
  if APath = '' then Exit;
  ExtraItems := TList.Create;
  try

  if IsFolderContext then
    TargetDir := APath
  else
    TargetDir := ExtractFilePath(ExcludeTrailingPathDelimiter(APath));

  FolderPIDL := GetPIDLFromPath(TargetDir);
  if FolderPIDL = nil then Exit;

  try
    if Succeeded(SHGetDesktopFolder(DesktopFolder)) then
    begin
      if Succeeded(DesktopFolder.BindToObject(FolderPIDL, nil, IID_IShellFolder, Pointer(ParentFolder))) then
      begin
        ContextMenu := nil;

        if IsFolderContext then
        begin
          ParentFolder.CreateViewObject(Handle, IID_IContextMenu, Pointer(ContextMenu));
        end
        else
        begin
          FullPIDL := GetPIDLFromPath(APath);
          if FullPIDL <> nil then
          begin
            ChildPIDL := ILFindLastID(FullPIDL);
            ParentFolder.GetUIObjectOf(0, 1, ChildPIDL, IID_IContextMenu, nil, Pointer(ContextMenu));
            CoTaskMemFree(FullPIDL);
          end;
        end;

        if ContextMenu <> nil then
        begin
          HMenuPopup := CreatePopupMenu;
          if HMenuPopup <> 0 then
          begin
            try
              HRes := ContextMenu.QueryContextMenu(HMenuPopup, 0, 1, $7FFF, CMF_NORMAL);
              if Succeeded(HRes) then
              begin
                CmdNewFolder := (HRes and $FFFF) + 1;
                CmdNewFile   := CmdNewFolder + 1;
                CmdPaste     := CmdNewFile + 1;

                if IsFolderContext then
                begin
                  CanPaste := IsClipboardFormatAvailable(CF_HDROP);

                  InsertMenuW(HMenuPopup, 0, MF_BYPOSITION or MF_STRING, CmdNewFolder, PWideChar(UTF8ToUTF16(sLvMenuNewFolder)));
                  InsertMenuW(HMenuPopup, 1, MF_BYPOSITION or MF_STRING, CmdNewFile, PWideChar(UTF8ToUTF16(sLvMenuNewText)));

                  if CanPaste then
                    InsertMenuW(HMenuPopup, 2, MF_BYPOSITION or MF_STRING, CmdPaste, PWideChar(UTF8ToUTF16(sLvMenuPaste)))
                  else
                    InsertMenuW(HMenuPopup, 2, MF_BYPOSITION or MF_STRING or MF_GRAYED, CmdPaste, PWideChar(UTF8ToUTF16(sLvMenuPaste)));

                  InsertMenuW(HMenuPopup, 3, MF_BYPOSITION or MF_SEPARATOR, 0, nil);
                  // 先頭に「表示」「並べ替え」（エクスプローラーと同じ位置）
                  AddViewSortMenus(HMenuPopup, CmdPaste + 1);
                end;

                // アプリの独自メニュー（項目の上／空白部分）を追加する
                if IsFolderContext then
                  ExtraMenuInsert(HMenuPopup, FExtraBackgroundMenu, FExtraMenuPosition, Self, ExtraItems)
                else
                  ExtraMenuInsert(HMenuPopup, FExtraItemMenu, FExtraMenuPosition, Self, ExtraItems);

                ScreenPt := ClientToScreen(APoint);
                // 「送る」などのサブメニューが正しく表示されるよう、共通部品で表示する
                MenuCmd := TrackShellContextMenu(Handle, HMenuPopup, ContextMenu, ScreenPt.X, ScreenPt.Y);

                if MenuCmd = 0 then
                  // 何も選ばれなかった
                else if ExtraMenuClick(ExtraItems, MenuCmd) then
                  // 独自メニューの項目：その項目の OnClick を呼んだ
                else if MenuCmd = CmdNewFolder then
                begin
                  CreatedPath := CreateNewFolderInRoot;
                  if CreatedPath <> '' then
                    FocusAndRenamePath(CreatedPath);
                end
                else if MenuCmd = CmdNewFile then
                begin
                  CreatedPath := CreateNewFileInRoot('.txt');
                  if CreatedPath <> '' then
                    FocusAndRenamePath(CreatedPath);
                end
                else if MenuCmd = CmdPaste then
                begin
                  PasteToRoot;
                end
                else if IsFolderContext and (MenuCmd >= CmdPaste + 1) and (MenuCmd <= CmdPaste + CViewSortMenuCount) then
                begin
                  // 「表示」「並べ替え」
                  case MenuCmd - CmdPaste of
                    1: SetView(vsIcon);
                    2: SetView(vsSmallIcon);
                    3: SetView(vsList);
                    4: SetView(vsReport);
                    5..8: SortBy(Integer(MenuCmd - CmdPaste) - 5, FSortAscending);
                    9: SortBy(FSortColumn, True);
                    10: SortBy(FSortColumn, False);
                  end;
                end
                else
                begin
                  Verb := ShellMenuVerb(ContextMenu, MenuCmd - 1);
                  if SameText(Verb, 'rename') then
                    // シェルの「名前の変更」はこの画面では動かないため、自前の名前変更に切り替える
                    RenameSelectedFile
                  else
                  begin
                    if SameText(Verb, 'paste') then
                      SelectNewItemsOnNextRefresh;
                    // エクスプローラーと同じく、作業フォルダー（表示中のフォルダー）を渡して実行する
                    ShellInvokeMenuCommand(ContextMenu, Handle, MenuCmd - 1, TargetDir);
                    // 表示の更新はフォルダー変更監視に任せる
                  end;
                end;
              end;
            finally
              DestroyMenu(HMenuPopup);
            end;
          end;
        end;
      end;
    end;
  finally
    CoTaskMemFree(FolderPIDL);
  end;
  finally
    ExtraItems.Free;
  end;
end;

procedure TCListView.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
var
  I: Integer;
  Path: string;
begin
  I := IndexAtPos(MousePos.X, MousePos.Y);
  if I >= 0 then
  begin
    SetItemState(I, LVIS_SELECTED, LVIS_SELECTED);
    Path := EntPath(I);
    DisplayShellContextMenu(Path, MousePos, False);
  end
  else if FResultsMode then
    ShowResultsBackgroundMenu(MousePos)
  else
  begin
    Path := Root;
    DisplayShellContextMenu(Path, MousePos, True);
  end;
  Handled := True;
  inherited DoContextPopup(MousePos, Handled);
end;

procedure TCListView.KeyDown(var Key: Word; Shift: TShiftState);
var
  CreatedPath: string;
begin
  // 1. BackSpace で親フォルダーへ移動
  if (Key = VK_BACK) and (Shift = []) then
  begin
    if NavigateUp then
      Key := 0;
  end
  // 2. ENTER で選択項目を開く
  else if (Key = VK_RETURN) and (Shift = []) then
  begin
    DblClick;
    Key := 0;
  end
  // 3. Ctrl + Shift + N で新規フォルダー作成
  else if (ssCtrl in Shift) and (ssShift in Shift) and (Key = VK_N) then
  begin
    if not FResultsMode then
    begin
      CreatedPath := CreateNewFolderInRoot;
      if CreatedPath <> '' then
        FocusAndRenamePath(CreatedPath);
    end;
    Key := 0;
  end
  // 表示形式の切り替え（エクスプローラーと同じキー）
  else if (ssCtrl in Shift) and (ssShift in Shift) and
          ((Key = Ord('2')) or (Key = Ord('4')) or (Key = Ord('5')) or (Key = Ord('6'))) then
  begin
    case Key of
      Ord('2'): SetView(vsIcon);
      Ord('4'): SetView(vsSmallIcon);
      Ord('5'): SetView(vsList);
      Ord('6'): SetView(vsReport);
    end;
    Key := 0;
  end
  // 4. Ctrl + A ですべて選択
  else if (ssCtrl in Shift) and (Key = VK_A) then
  begin
    SelectAllItems;
    Key := 0;
  end
  // 5. Ctrl + C でコピー
  else if (ssCtrl in Shift) and (Key = VK_C) then
  begin
    CopySelected;
    Key := 0;
  end
  // 6. Ctrl + X で切り取り
  else if (ssCtrl in Shift) and (Key = VK_X) then
  begin
    CutSelected;
    Key := 0;
  end
  // 7. Ctrl + V で貼り付け
  else if (ssCtrl in Shift) and (Key = VK_V) then
  begin
    PasteToRoot;
    Key := 0;
  end
  // 6. F5 で最新情報に更新
  else if Key = VK_F5 then
  begin
    Application.QueueAsyncCall(@DoAsyncRefresh, 0);
    Key := 0;
  end
  // 7. F2 で名前の変更
  else if Key = VK_F2 then
  begin
    RenameSelectedFile;
    Key := 0;
  end
  // 8. Delete で削除（Shift + Delete は完全削除）
  else if Key = VK_DELETE then
  begin
    DeleteSelectedFiles(ssShift in Shift);
    Key := 0;
  end;

  inherited KeyDown(Key, Shift);
end;

procedure TCListView.DeleteSelectedFiles(APermanent: Boolean);
var
  I: Integer;
  DeletePaths: string;
  AnyGone: Boolean;
begin
  if SelectedCount = 0 then Exit;

  DeletePaths := '';
  I := SelNext(-1);
  while I >= 0 do
  begin
    DeletePaths := DeletePaths + EntPath(I) + #0;
    I := SelNext(I);
  end;

  // 表示の更新はフォルダー変更監視に任せる
  if DeletePaths <> '' then
    PerformFileOperation(FO_DELETE, DeletePaths, '', not APermanent);

  // 検索結果の表示は、監視していないので、なくなった項目を自分で外す
  if FResultsMode then
  begin
    AnyGone := False;
    I := SelNext(-1);
    while I >= 0 do
    begin
      if not (FileExists(EntPath(I)) or DirectoryExists(EntPath(I))) then
      begin
        FEnts[I].Flags := 4;
        AnyGone := True;
      end
      else
        FEnts[I].Flags := 0;
      I := SelNext(I);
    end;
    if AnyGone then
    begin
      SetItemState(-1, LVIS_SELECTED, 0);
      CompactEnts;
      SetEntCount(FCount);
      Repaint;
    end;
  end;
end;

procedure TCListView.CopySelected;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    GetSelectedPaths(L);
    if L.Count > 0 then
      ShellInvokeVerbOnItems(Handle, L, 'copy');
  finally
    L.Free;
  end;
end;

procedure TCListView.CutSelected;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    GetSelectedPaths(L);
    if L.Count > 0 then
      ShellInvokeVerbOnItems(Handle, L, 'cut');
  finally
    L.Free;
  end;
end;

procedure TCListView.PasteToRoot;
begin
  if Root = '' then Exit;
  if FResultsMode then Exit;   // 検索結果の表示：貼り付ける場所がない
  // 貼り付けた項目は、監視による更新時に選択状態にする
  SelectNewItemsOnNextRefresh;
  // 同じフォルダーへの貼り付けは、シェルが「〜 - コピー」の名前で複製する
  ShellInvokeVerbOnFolder(Handle, Root, 'paste');
end;

procedure TCListView.SelectAllItems;
begin
  // 全行を 1 回のメッセージで選択する（行ごとに設定すると 10 万件では遅い）
  if MultiSelect then
    SetItemState(-1, LVIS_SELECTED, LVIS_SELECTED);
end;

procedure TCListView.DoAsyncRefresh({%H-}Data: PtrInt);
var
  CurrentRoot, FocusedName, TopName, FocusLow, TopLow, Key: string;
  SelNames, OldNames: TCNameMap;
  I, N, F, T, TopIndex, FocusNew, RestoredCount: Integer;
  SelectNew, WasDirty: Boolean;
begin
  if not HandleAllocated then Exit;
  if csDestroying in ComponentState then Exit;
  if FResultsMode then Exit;   // 検索結果の表示：読み直さない（結果を消さないため）

  SelectNew := FSelectNewItems;
  FSelectNewItems := False;
  // 全件読み直すので、行単位の反映待ちは不要になる
  FPendingChanges.Clear;
  FNeedFullRefresh := False;
  WasDirty := FSelectionDirty;

  SelNames := TCNameMap.Create;
  OldNames := TCNameMap.Create;
  try
    // 1. 更新前の状態を記憶（行は名前で覚える）
    N := EntCount;
    I := SelNext(-1);
    while (I >= 0) and (I < N) do
    begin
      SelNames.AddOrSetValue(UTF8LowerCase(FEnts[I].Name), 1);
      I := SelNext(I);
    end;
    FocusedName := '';
    F := FocusIdx;
    if (F >= 0) and (F < N) then FocusedName := FEnts[F].Name;
    TopName := '';
    if HandleAllocated and (N > 0) then
    begin
      T := Integer(SendMessage(Handle, LVM_GETTOPINDEX, 0, 0));
      if (T >= 0) and (T < N) then TopName := FEnts[T].Name;
    end;
    if SelectNew then
      for I := 0 to N - 1 do
        OldNames.AddOrSetValue(UTF8LowerCase(FEnts[I].Name), 1);

    SendMessage(Handle, WM_SETREDRAW, WPARAM(False), 0);
    try
      // 2. 読み直し
      CurrentRoot := Root;
      if CurrentRoot <> '' then
      begin
        Root := '';
        Root := CurrentRoot;
      end
      else
        Refresh;

      PopulateFileDateTimes;
      ApplySort;
      FSortPending := False;   // 並べ替えは済んだので、ここで表示に反映する（続く選択の復元に要る）
      N := EntCount;

      // 3. 貼り付け・ドロップ後は、新しく現れた項目を選択対象にする
      if SelectNew then
      begin
        SelNames.Clear;
        FocusedName := '';
        for I := 0 to N - 1 do
        begin
          Key := UTF8LowerCase(FEnts[I].Name);
          if not OldNames.ContainsKey(Key) then SelNames.AddOrSetValue(Key, 1);
        end;
      end;

      // 4. 選択・フォーカスを復元
      FocusNew := -1;
      TopIndex := -1;
      RestoredCount := 0;
      FocusLow := UTF8LowerCase(FocusedName);
      TopLow := UTF8LowerCase(TopName);
      if (SelNames.Count > 0) or (FocusLow <> '') or (TopLow <> '') then
        for I := 0 to N - 1 do
        begin
          Key := UTF8LowerCase(FEnts[I].Name);
          if SelNames.ContainsKey(Key) then
          begin
            SetItemState(I, LVIS_SELECTED, LVIS_SELECTED);
            Inc(RestoredCount);
            if SelectNew and (FocusNew < 0) then FocusNew := I;
          end;
          if (FocusLow <> '') and (Key = FocusLow) then FocusNew := I;
          if (TopLow <> '') and (Key = TopLow) then TopIndex := I;
        end;
      if FocusNew >= 0 then
        SetItemState(FocusNew, LVIS_FOCUSED, LVIS_FOCUSED);

      // 選択内容が更新前と同じなら、選択変更イベントは出さない
      if (not SelectNew) and (RestoredCount = SelNames.Count) then
        FSelectionDirty := WasDirty;

      // 5. スクロール位置を復元（貼り付け後は、選択した先頭の項目が見えるようにする）
      if SelectNew and (FocusNew >= 0) then
        EnsureVisibleIdx(FocusNew)
      else if (TopIndex >= 0) and (N > 0) then
      begin
        // 一度末尾を表示してから目的の項目を表示すると、その項目が先頭に来る
        EnsureVisibleIdx(N - 1);
        EnsureVisibleIdx(TopIndex);
      end;
    finally
      SendMessage(Handle, WM_SETREDRAW, WPARAM(True), 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW);
    end;
  finally
    SelNames.Free;
    OldNames.Free;
  end;
  // ツリー側の更新は、ツリー自身のフォルダー変更監視に任せる
end;

// ---------------------------------------------------------------
// D&D（ドラッグの開始は OLE。アプリ内・他のアプリへのドラッグとも同じ仕組み）
// ---------------------------------------------------------------

procedure TCListView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  // 項目の上で左／右ボタンが押されたら、ドラッグの準備だけしておく（右ドラッグはメニュー付きのドロップ）
  FDragArmed := (Button in [mbLeft, mbRight]) and not IsEditing and (IndexAtPos(X, Y) >= 0);
  FDragButton := Button;
  FDragStartPt.X := X; // Point() は Windows ユニットの型 POINT と衝突するため使わない
  FDragStartPt.Y := Y;
end;

procedure TCListView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if not FDragArmed then Exit;
  if ((FDragButton = mbLeft) and not (ssLeft in Shift)) or
     ((FDragButton = mbRight) and not (ssRight in Shift)) then
  begin
    FDragArmed := False;
    Exit;
  end;

  // 一定距離動いたらドラッグ開始。
  // ここ（マウス移動の処理中）で直接始めると、リストビューがマウスを捕捉したままになり、
  // ドロップ先がリスト表示から切り替わらない（エクスプローラー等へドロップできない）。
  // そのため、リストビュー自身のマウス処理が終わった後に開始する。
  if (Abs(X - FDragStartPt.X) >= GetSystemMetrics(SM_CXDRAG)) or
     (Abs(Y - FDragStartPt.Y) >= GetSystemMetrics(SM_CYDRAG)) then
  begin
    FDragArmed := False;
    PostMessage(Handle, CM_CSTARTDRAG, 0, 0);
  end;
end;

procedure TCListView.StartOleDrag;
var
  L: TStringList;
  Effect: DWORD;
  Dropped: Boolean;
  VKey: Integer;
begin
  if not HandleAllocated or (csDestroying in ComponentState) then Exit;
  // ボタンが既に離されていたら、ドラッグしない（クリックだった）
  if FDragButton = mbRight then VKey := VK_RBUTTON else VKey := VK_LBUTTON;
  if GetKeyState(VKey) >= 0 then Exit;

  L := TStringList.Create;
  try
    GetSelectedPaths(L);
    if L.Count = 0 then Exit;
    // リストビューのマウス捕捉を解放してから、ドラッグを開始する
    ReleaseCapture;
    // アプリ内のドロップ先で禁止判定に使うため、ドラッグ中の項目を登録しておく
    ShellDragBegin(Self, L);
    try
      // OLE のドラッグを開始する（ドロップ・取り消しまでここで待つ）。
      // コピー／移動はドロップ先（シェル）が行う。表示の更新はフォルダー変更監視に任せる。
      Dropped := ShellDoDragDrop(Handle, L, True, Effect);
      ShellDragLog('TCListView.DoDragDrop dropped=' + BoolToStr(Dropped, True) +
        ' effect=' + IntToStr(Effect));
    finally
      ShellDragEnd;
      ReleaseCapture;
    end;
  finally
    L.Free;
  end;
end;

procedure TCListView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDragArmed := False;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TCListView.SetDropHilite(AIdx: Integer);
begin
  if FDropIdx = AIdx then Exit;
  FDropIdx := AIdx;
  // 枠を描き直す（前の枠を消し、新しい枠を描く）
  if HandleAllocated then
    Invalidate;
end;

procedure TCListView.DrawDropFrame;
var
  R: TRect;
  DC: HDC;
  Br: HBRUSH;
begin
  if (FDropIdx < 0) or not HandleAllocated then Exit;
  R := Default(TRect);
  R.Left := LVIR_BOUNDS;
  if SendMessage(Handle, LVM_GETITEMRECT, WPARAM(PtrInt(FDropIdx)), LPARAM(@R)) = 0 then Exit;
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  DC := GetDC(Handle);
  if DC = 0 then Exit;
  Br := CreateSolidBrush(ColorToRGB(clHighlight));
  try
    // 2px の枠
    FrameRect(DC, R, Br);
    InflateRect(R, -1, -1);
    FrameRect(DC, R, Br);
  finally
    DeleteObject(Br);
    ReleaseDC(Handle, DC);
  end;
end;

function TCListView.OleResolveDrop(const AScreenPt: TPoint): string;
var
  Pt: TPoint;
  Idx, Hilite: Integer;
  P: string;
begin
  Result := '';
  if (Root = '') or not HandleAllocated then Exit;
  if FResultsMode then Exit;   // 検索結果の表示：受け取る場所がない
  FOleDragOver := True;
  FDragTimer.Enabled := True; // 端での自動スクロール

  // ドロップ先：フォルダー項目 = そのフォルダー、ZIP = その ZIP、それ以外 = 表示中のフォルダー
  Pt := ScreenToClient(AScreenPt);
  Idx := IndexAtPos(Pt.X, Pt.Y);
  Result := Root;
  Hilite := -1;
  if Idx >= 0 then
  begin
    P := EntPath(Idx);
    if (P <> '') and (DirectoryExists(P) or SameText(ExtractFileExt(P), '.zip')) then
    begin
      Result := P;
      Hilite := Idx;
    end;
  end;

  // アプリ内から始めたドラッグは、禁止判定（自分自身・配下、同じフォルダーへの移動）を行う
  if ShellDragIsActive and
     (ShellDecideDropEffect(ShellDragPaths, Result, ShellDragKeyState) = cdeNone) then
  begin
    Result := '';
    Hilite := -1;
  end;
  SetDropHilite(Hilite);
end;

procedure TCListView.OleDropLeave;
begin
  FOleDragOver := False;
  FDragTimer.Enabled := False;
  SetDropHilite(-1);
end;

procedure TCListView.OleDropped(const AFolder: string);
begin
  // 表示中のフォルダーへのドロップなら、追加された項目を選択状態にする
  if SameText(ExcludeTrailingPathDelimiter(AFolder), ExcludeTrailingPathDelimiter(Root)) then
    SelectNewItemsOnNextRefresh;
end;

procedure TCListView.DragTimerTick({%H-}Sender: TObject);
const
  Margin = 20;
var
  Pt: TPoint;
begin
  if not (ShellDragIsActive or FOleDragOver) or not HandleAllocated then
  begin
    FDragTimer.Enabled := False;
    SetDropHilite(-1);
    Exit;
  end;

  Pt := ScreenToClient(Mouse.CursorPos);
  // カーソルが外に出ていたら止める（戻ってきたら DragOver で再開する）
  if (Pt.X < 0) or (Pt.X >= ClientWidth) or (Pt.Y < -Margin) or (Pt.Y >= ClientHeight + Margin) then
  begin
    FDragTimer.Enabled := False;
    Exit;
  end;

  // 上下の端に近ければ1行ずつスクロール
  if Pt.Y < Margin then
    SendMessage(Handle, WM_VSCROLL, SB_LINEUP, 0)
  else if Pt.Y >= ClientHeight - Margin then
    SendMessage(Handle, WM_VSCROLL, SB_LINEDOWN, 0);
end;


end.
