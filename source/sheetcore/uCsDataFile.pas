{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile
  TCsheet のデータ層の、ファイルの読み書き（段階 D8）：独自の形式（.cxls の 2 進数は uCsCxls）・CSV・xlsx。設計書：TCsheet_DataLayer_Design.md
  画面（uCsheet）は、ここを包んで、画面の後始末（行と列の数・見出し・選択・変更の印）をする。
  LCL を使わない（FCL と LazUtils だけ）。画面なしのプログラムでも、TCsWorkbook・TCsSheetData を、読む・保存する。 }
unit uCsDataFile;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Generics.Collections, fpjson, laz2_dom, uCsData, uCsCxls;

type
  TCsEncoding = (ceAuto, ceUtf8, ceUtf8Bom, ceCp932);   // CSV の文字コード（ceAuto は、読み込みの自動判定／書き出しは UTF-8 BOM つき）

  { xlsx を読み込んだときに、捨てた・近似した項目の一覧（TCsheet 設計書 18.9） }
  TCsXlsxReport = class
  private
    FItems: TStringList;
    function GetCount: Integer;
    function GetSheetName(AIndex: Integer): string;
    function GetItemName(AIndex: Integer): string;
    function GetItemCount(AIndex: Integer): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const ASheet, AItem: string; ACount: Integer = 1);
    function Text: string;
    property Count: Integer read GetCount;
    property SheetName[AIndex: Integer]: string read GetSheetName;     // シートに関係しない項目は ''
    property ItemName[AIndex: Integer]: string read GetItemName;
    property ItemCount[AIndex: Integer]: Integer read GetItemCount;
  end;

  { 読み込む xlsx（ブックの XML・シートの一覧・書式を、先に読んである）。シートの JSON は、1 枚ずつ作る }
  TCsXlsxSource = class
  public
    { 段階 F9：ブックの保護（workbookProtection の lockStructure と、古い形のハッシュ） }
    LockStructure: Boolean;
    BookHash: string;
  private
    FR: TObject;                 // TXlReader
    FWb: TObject;                // xl/workbook.xml（TXMLDocument）
    FNames, FTargets: TStringList;
    function GetReport: TCsXlsxReport;
  public
    constructor Create(const AFileName: string);         // 誤りは ECsFormat
    destructor Destroy; override;
    function SheetCount: Integer;
    function SheetName(AIndex: Integer): string;         // ファイルのままの名前
    function FixedName(AIndex: Integer): string;         // シート名の決まりに合わせた名前
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;   // 独自の形式の、シート 1 枚（呼んだ側が解放する）
    function HasNames: Boolean;                          // 名前の定義がある
    procedure LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);  // 名前の定義を、ブックのエンジンに入れる（前の名前は消す）
    function TakeReport: TCsXlsxReport;                  // 報告を受け取る（呼んだ側が解放する）
    function DefFontName: string;
    function DefFontSize: Double;
    property Report: TCsXlsxReport read GetReport;
  end;

  { 段階 F8：読み込む ods（content.xml・styles.xml・settings.xml を、先に読んである）。使い方は TCsXlsxSource と同じ }
  TCsOdsSource = class
  public
    { 段階 F9：ブックの保護（シートの構成） }
    LockStructure: Boolean;
    BookHash: string;
  private
    FR: TObject;                 // TOdReader
    function GetReport: TCsXlsxReport;
  public
    constructor Create(const AFileName: string);         // 誤りは ECsFormat
    destructor Destroy; override;
    function SheetCount: Integer;
    function SheetName(AIndex: Integer): string;
    function FixedName(AIndex: Integer): string;
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
    function HasNames: Boolean;                          // 名前の定義がある
    procedure LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);
    function TakeReport: TCsXlsxReport;
    function ActiveSheet: Integer;                       // settings.xml の ActiveTable（なければ 0）
    function DefFontName: string;
    function DefFontSize: Double;
    property Report: TCsXlsxReport read GetReport;
  end;

  { 段階 F10：読み込む xls（Excel 97〜2003。BIFF8）。ブックの部分（書式・文字の表・名前）を、先に読んである。使い方は TCsOdsSource と同じ }
  TCsXlsSource = class
  public
    { 段階 F9：ブックの保護（シートの構成） }
    LockStructure: Boolean;
    BookHash: string;
  private
    FR: TObject;                 // TXsReader
    function GetReport: TCsXlsxReport;
  public
    constructor Create(const AFileName: string);         // 誤りは ECsFormat（OLE2 でない・BIFF8 でない・暗号化）
    destructor Destroy; override;
    function SheetCount: Integer;
    function SheetName(AIndex: Integer): string;
    function FixedName(AIndex: Integer): string;
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
    function HasNames: Boolean;
    procedure LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);
    function TakeReport: TCsXlsxReport;
    function ActiveSheet: Integer;                       // WINDOW1 の itabCur（なければ 0）
    function DefFontName: string;                        // FONT の 0 番
    function DefFontSize: Double;
    property Report: TCsXlsxReport read GetReport;
  end;

  { 段階 F12：文字の表の形式（HTML・Markdown の表・MediaWiki の表） }
  TCsTextTable = (ttHtml, ttMarkdown, ttWiki);

  { 段階 F11：読み込む HTML（表 <table> 1 つが、シート 1 枚）。使い方は TCsOdsSource と同じ。
    段階 F12：AFormat で Markdown・Wiki の表も（HTML の形に直して読む） }
  TCsHtmlSource = class
  public
    { 段階 F9：ブックの保護（シートの構成） }
    LockStructure: Boolean;
    BookHash: string;
  private
    FR: TObject;                 // THtReader
    function GetReport: TCsXlsxReport;
  public
    constructor Create(const AFileName: string; AFormat: TCsTextTable = ttHtml);   // 誤りは ECsFormat（表がない）
    destructor Destroy; override;
    function SheetCount: Integer;
    function SheetName(AIndex: Integer): string;         // data-sheet-name・caption（なければ SheetN）
    function FixedName(AIndex: Integer): string;
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
    function HasNames: Boolean;                          // いつも False（HTML に名前の定義はない）
    procedure LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);   // 前の名前を消すだけ
    function TakeReport: TCsXlsxReport;
    function ActiveSheet: Integer;                       // いつも 0
    function DefFontName: string;                        // body・table・td の font-family（なければ ''）
    function DefFontSize: Double;
    property Report: TCsXlsxReport read GetReport;
  end;

var
  { 色を RGB にする（システムの色など）。画面（uCsheet）が、LCL の ColorToRGB を置く。nil なら、下の 24 ビット }
  CsColorToRGBHook: function(AColor: TCsColor): TCsColor = nil;
  { 試験用（段階 P4）：xlsx の XML を、前からの XML の木（DOM）で読む。False（ふつう）は、木を作らずに順に読む }
  CsXlsxUseDom: Boolean = False;
  { 試験用（段階 P4）：シートの XML を、順に読んだ回数 }
  CsXlsxPullCount: Integer = 0;

function CsColorToRGB(AColor: TCsColor): TCsColor;

{ 数・書式の文字（保存形式・クリップボード） }
function CsFloatText(AValue: Double): string;
function CsNumToStr(AValue: Double): string;
function CsStrToNum(const S: string; out AValue: Double): Boolean;
function CsStyleToJson(const S: TCsStyle): TJSONObject;
function CsJsonToStyle(O: TJSONObject): TCsStyle;
function CsRichToJson(const ARuns: TCsRichRuns): TJSONArray;
function CsRichFromJson(AArr: TJSONArray): TCsRichRuns;
function CsJsonStr(const S: string): string;

{ JSON の検査（誤りは ECsFormat） }
procedure CsBad(const AMsg: string);
function JsGet(AObj: TJSONObject; const AName: string; ARequired: Boolean): TJSONData;
function JsInt(AData: TJSONData; const AWhat: string; AMin, AMax: Int64): Int64;
function JsObj(AData: TJSONData; const AWhat: string): TJSONObject;
function JsArr(AData: TJSONData; const AWhat: string): TJSONArray;
function JsStr(AData: TJSONData; const AWhat: string): string;
function JsNum(AData: TJSONData; const AWhat: string): Double;
{ 段階 F5：条件付き書式の規則 ⇔ JSON のオブジェクト（独自の形式と、xlsx の読み込みで使う） }
function CsCondToJson(const R: TCsCondRule): TJSONObject;
function CsCondFromJson(O: TJSONObject; out R: TCsCondRule): Boolean;
function CsParseDoc(AStream: TStream): TJSONObject;           // 本（{"format":"CXSheet",…}）を読む（.cxls の 2 進数）
function CsIsValidSheetName(const AName: string): Boolean;    // 1〜31 文字・\ / ? * [ ] : は使えない・最初と最後に ' は付けない

{ シート 1 枚の JSON（オブジェクト 1 つ）。同じ内容は、いつも同じ文字になる }
procedure CsExportSheetJson(AData: TCsSheetData; AStream: TStream);
{ 読む：すべてを検査してから、入れ替える（誤りは ECsFormat で、シートは元のまま）。式は登録し直さない。
  ABefore は、検査のあと、入れ替える前に呼ぶ（画面が、編集の取り消しなどをする） }
procedure CsImportSheetData(ASheet: TCsSheetData; AData: TJSONObject; ABefore: TCsSheetNotify = nil);
procedure CsImportSheetJson(ASheet: TCsSheetData; AData: TJSONObject);      // 上と、変化の知らせ
{ シート 1 枚を、本の形式（1 枚だけの本）で }
procedure CsSaveSheet(ASheet: TCsSheetData; AStream: TStream);
procedure CsLoadSheet(ASheet: TCsSheetData; AStream: TStream);              // 式を登録し直して、計算する
procedure CsSaveSheetFile(ASheet: TCsSheetData; const AFileName: string);   // .cxls で保存
procedure CsLoadSheetFile(ASheet: TCsSheetData; const AFileName: string);

{ CSV（TCsheet 設計書 11.2） }
function CsCsvField(const S: string): string;
function CsParseCsv(const S: string): specialize TArray<TStringDynArray>;
function CsIsValidUtf8(const S: string): Boolean;
procedure CsSaveCsv(ASheet: TCsSheetData; const AFileName: string; const ARange: TCsRange; AEncoding: TCsEncoding = ceUtf8Bom); overload;
procedure CsSaveCsv(ASheet: TCsSheetData; const AFileName: string; AEncoding: TCsEncoding = ceUtf8Bom); overload;   // 使っている範囲
{ 読む：入らなかった（シートの外の）値の数を返す。1 つの操作（1 回で元に戻せる） }
function CsLoadCsv(ASheet: TCsSheetData; const AFileName: string; AStartCol: Integer = 0; AStartRow: Integer = 0;
  AEncoding: TCsEncoding = ceAuto): Integer;
function CsLoadCsvEx(ASheet: TCsSheetData; const AFileName: string; AStartCol, AStartRow: Integer; AEncoding: TCsEncoding;
  AToday: TDateTime; ACheck: TCsFormulaCheck; out ABox: TCsRange; out AAny: Boolean): Integer;

{ ブック（ASheets は、ファイルでのシートの順。名前の定義の範囲は、この順の番号） }
procedure CsNameAt(ABook: TCsWorkbook; const ASheets: TCsSheetList; AIndex: Integer; out AName: string;
  out AScopeIndex: Integer; out ADef: string);                // 範囲：-1 ブック全体・0 から シートの番号・-2 消えたシート
function CsNamesJson(ABook: TCsWorkbook; const ASheets: TCsSheetList): string;
procedure CsLoadJsonNames(ABook: TCsWorkbook; const ASheets: TCsSheetList; AData: TJSONObject);
procedure CsWriteBookJson(ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer; AStream: TStream);
{ 上を、2 進数（.cxls）で書く }
procedure CsWriteBook(ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer; AStream: TStream);
procedure CsResyncBook(ABook: TCsWorkbook; const ASheets: TCsSheetList; AReport: TCsXlsxReport);   // 式を登録し直して、計算する
{ 画面なしのブック（TCsWorkbook の、いまのシートを、すべて入れ替える。誤りは ECsFormat で、元のまま） }
procedure CsSaveBook(ABook: TCsWorkbook; AStream: TStream);
procedure CsLoadBook(ABook: TCsWorkbook; AStream: TStream);
{ 拡張子で形式を決める（大小は問わない）。知らない拡張子は ECsFormat。
  .cxls・.xlsx・.xls・.ods：全部のシート／.csv・.html・.md・.wiki：先頭のシート 1 枚（読み込みは、csv は先頭のシートの A1 から・
  html・md・wiki は表ごとにシート）。AReport：捨てた・書けなかったもの（なければ nil。呼んだ側が解放する） }
type
  TCsFileKind = (fkCxls, fkXlsx, fkXls, fkOds, fkCsv, fkHtml, fkMarkdown, fkWiki);
function CsFileKindOf(const AFileName: string): TCsFileKind;
procedure CsSaveBookFile(ABook: TCsWorkbook; const AFileName: string); overload;
procedure CsSaveBookFile(ABook: TCsWorkbook; const AFileName: string; out AReport: TCsXlsxReport); overload;
procedure CsLoadBookFile(ABook: TCsWorkbook; const AFileName: string); overload;
procedure CsLoadBookFile(ABook: TCsWorkbook; const AFileName: string; out AReport: TCsXlsxReport); overload;

{ xlsx（TCsheet 設計書 18 章） }
function CsXlsxNamesXml(ABook: TCsWorkbook; const ASheets: TCsSheetList): string;
procedure CsWriteXlsx(const AFileName: string; ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer;
  const ADefFont: string; ADefSize: Integer);
procedure CsSaveXlsx(ABook: TCsWorkbook; const AFileName: string; const ADefFont: string = 'Calibri'; ADefSize: Integer = 11);
function CsLoadXlsx(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;   // 報告は、呼んだ側が解放する

{ 段階 F8：ods（OpenDocument の表計算）。TCsheet_TestSpec.md 33 章 }
procedure CsWriteOds(const AFileName: string; ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer;
  const ADefFont: string; ADefSize: Double);
procedure CsSaveOds(ABook: TCsWorkbook; const AFileName: string; const ADefFont: string = 'Calibri'; ADefSize: Double = 11);
function CsLoadOds(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;    // 報告は、呼んだ側が解放する

{ 段階 F10：xls（Excel 97〜2003。BIFF8）。TCsheet_TestSpec.md 34 章。
  書き出しでは、xls に書けないもの（65536 行・256 列の外のセル・xls にない条件付き書式など）を AReport に足す（nil なら足さない） }
procedure CsWriteXls(const AFileName: string; ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer;
  const ADefFont: string; ADefSize: Double; AReport: TCsXlsxReport = nil);
function CsSaveXls(ABook: TCsWorkbook; const AFileName: string; const ADefFont: string = 'Calibri';
  ADefSize: Double = 11): TCsXlsxReport;                                            // 書けなかったもの（呼んだ側が解放する）
function CsLoadXls(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;    // 報告は、呼んだ側が解放する
{ OLE2 の複合ファイル（xls の入れ物）に、ストリームを 1 つだけ書く。APad：4096 バイトに満たないストリームを、
  4096 バイトまで 0 で埋める（False なら、小さいストリーム＝ミニストリームにする） }
procedure CsOleWrite(const AFileName, AStreamName: string; const AData: RawByteString; APad: Boolean = True);
{ OLE2 の複合ファイルから、ストリームを読む（名前は大小を問わない）。なければ False。OLE2 でなければ ECsFormat }
function CsOleRead(const AFileName, AStreamName: string; out AData: RawByteString): Boolean;

{ 段階 F11：HTML の表（TCsheet_TestSpec.md 35 章）。シート 1 枚（の範囲）を、表 1 つの HTML の文書（UTF-8）にする。
  HTML に書けないもの（条件付き書式・塗りつぶしの模様など）を AReport に足す（nil なら足さない） }
function CsHtmlText(ASheet: TCsSheetData; const ARange: TCsRange; const ADefFont: string = 'Calibri'; ADefSize: Double = 11;
  AReport: TCsXlsxReport = nil): string;
function CsSaveHtml(ASheet: TCsSheetData; const AFileName: string; const ADefFont: string = 'Calibri';
  ADefSize: Double = 11): TCsXlsxReport;                                            // A1 から使っている範囲まで。書けなかったもの
function CsLoadHtml(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;   // 表ごとにシート。報告は、呼んだ側が解放する
function CsLoadTextTable(ABook: TCsWorkbook; const AFileName: string; AFormat: TCsTextTable): TCsXlsxReport;

{ 段階 F12：Markdown の表（GitHub の形）・Wiki の表（MediaWiki の形）（TCsheet_TestSpec.md 37 章）。
  書き出しはシート 1 枚（の範囲）を表 1 つに。値は表示の文字（式は値。報告する）。AWithName で、シートの名前
  （Markdown は # の見出し、Wiki は |+）も書く。Markdown は太字・斜体・取り消し線・列の配置・リンクだけを持つ。
  読み込みは表ごとにシート 1 枚（Markdown は表の前の見出し、Wiki は |+ がシートの名前）。文字コードは BOM・UTF-8・Shift_JIS }
function CsMarkdownText(ASheet: TCsSheetData; const ARange: TCsRange; AReport: TCsXlsxReport = nil;
  AWithName: Boolean = False): string;
function CsSaveMarkdown(ASheet: TCsSheetData; const AFileName: string): TCsXlsxReport;   // A1 から使っている範囲まで
function CsLoadMarkdown(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
function CsWikiText(ASheet: TCsSheetData; const ARange: TCsRange; AReport: TCsXlsxReport = nil;
  AWithName: Boolean = False): string;
function CsSaveWiki(ASheet: TCsSheetData; const AFileName: string): TCsXlsxReport;
function CsLoadWiki(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;

{ 拡張 S1（設計書 TCsheet_Extension_Design.md 3.4）：xlsx の図（drawingN.xml）の中の、画像でない物を読む・書く口。
  種類ごとに読み手・書き手を CsRegisterXlsxObj で登録する。登録がなければ、今と同じく読むときは報告し、書くときは書かない }
type
  { 読むときの入り口：図の rels・部品の中身 }
  TCsXlsxPartReader = class
  public
    function RelTarget(const ARelId: string): string; virtual; abstract;               // 図の rels の番号 → 部品の名前（'xl/charts/chart1.xml' など）
    function PartData(const APart: string): RawByteString; virtual; abstract;           // 部品の中身（なければ ''）
    function PartDoc(const APart: string): TXMLDocument; virtual; abstract;             // 部品の XML（呼んだ側が消す。なければ nil）
    function PartRelTarget(const APart, ARelId: string): string; virtual; abstract;     // ほかの部品の rels の番号 → 部品の名前
    procedure Skipped(const AItem: string); virtual;                                     // 読めた物のうち、捨てた・近似した点を報告する（シートごとに、同じ名前は数える）
  end;
  { 書くときの入り口：部品を足す・番号をもらう }
  TCsXlsxPartWriter = class
  public
    { 部品を足す（APart は 'xl/charts/chart1.xml' の形）。図からの関係の番号（'rIdO1' など）を返す。
      AContentType が '' なら、[Content_Types] に書かない（拡張子の既定に任せる） }
    function AddPart(const APart, AContentType, ARelType: string; const AData: RawByteString): string; virtual; abstract;
    { 図から関係を張らない部品を足す（グラフの中から指す部品など） }
    procedure AddLoosePart(const APart, AContentType: string; const AData: RawByteString); virtual; abstract;
    function NextNo(const AKind: string): Integer; virtual; abstract;                   // 種類（'chart' など）ごとの、ブック全体の通し番号（1 から）
    function ShapeId: Integer; virtual; abstract;                                       // 図の中の物の番号（cNvPr の id。重ならない）
    function SheetName: string; virtual; abstract;                                      // 書いているシートの名前
    function ShapeIdOfName(const AName: string): Integer; virtual; abstract;            // 同じ図の中の、名前の物の番号（cNvPr の id。なければ 0。あとの物の分も分かる）
  end;
  { 読み手：アンカー（xdr:twoCellAnchor など）を見て、読めれば物の JSON（kind と位置を含む）を返す。読めなければ nil }
  TCsXlsxObjReader = function(AAnchor: TDOMNode; ACtx: TCsXlsxPartReader): TJSONObject;
  { 書き手：物 1 つを、xdr:wsDr の中に置く XML（アンカーごと）にする。書けなければ '' }
  TCsXlsxObjWriter = function(AObj: TCsObj; ACtx: TCsXlsxPartWriter): string;

procedure CsRegisterXlsxObj(const AKind: string; AReader: TCsXlsxObjReader; AWriter: TCsXlsxObjWriter);
{ 書き手の補助：物の位置の xdr:oneCellAnchor の始まり（xdr:from・xdr:ext まで）と、終わり（xdr:clientData を含む） }
function CsXlsxAnchorBegin(AObj: TCsObj): string;
function CsXlsxAnchorEnd: string;
{ 読み手の補助：アンカーの位置を、物の JSON に書く（col・row・dx・dy・w・h。点）。大きさは、中の xfrm の ext か、
  アンカーの ext。どちらもなく twoCellAnchor なら、終わりのセルを "_to" に書き、シートを読んだあとで列幅・行高から求める }
procedure CsXlsxAnchorToJson(AAnchor: TDOMNode; AObj: TJSONObject);
{ XML の補助（読み手・書き手が使う） }
function CsXmlChild(AParent: TDOMNode; const ALocalName: string): TDOMElement;     // 名前空間を除いた名前で、子を探す
function CsXmlAttr(AElem: TDOMNode; const AName: string; const ADef: string = ''): string;
function CsXmlLocal(ANode: TDOMNode): string;
function CsXmlEsc(const S: string): string;

implementation

uses
  Math, StrUtils, base64, sha1, jsonparser, LazUTF8, LConvEncoding, zipper, zstream, laz2_xmlread,
  uCsfTypes, uCsfParse, uCsfHost, uCsfEval, uCsfEngine, uCsfRefs, uCsfFuncs1, uCsfFuncs2, uCsfFuncs3, uCsfFuncs4, uCsfFuncs5,
  uCsfFuncs6, uCsfFuncs7, uCsfFuncs8, uCsfFuncs9, uCsfFuncs10, uCsfFuncs11, uCsfFuncs12, uCsfFuncs13, uCsfFuncs14, uCsLang;

resourcestring
  rsMergedCellsNotSupportedIn = '結合（%s に書けない）';
  rsCommentsNotSupportedIn = 'コメント（%s に書けない）';
  rsCondFormatNotSupportedIn = '条件付き書式（%s に書けない）';
  rsPicturesNotSupportedIn = '画像（%s に書けない）';
  rsSheetProtectionNotSupportedIn = 'シートの保護（%s に書けない）';
  rsSheetSHasDRowsWhich = 'シート「%s」は %d 行あり、%s の上限（%d 行）を超えるので、保存できません。.cxls か CSV で保存してください';
  rsIsTooShort = ' の長さが足りません';
  rsMsg = '「' + '';
  rsIsMissing = '」がありません';
  rsIsNotAnInteger = ' が整数ではありません';
  rsIsOutOfRange = ' が範囲外です';
  rsIsNotAnObject = ' がオブジェクトではありません';
  rsIsNotAnArray = ' が配列ではありません';
  rsIsNotAString = ' が文字ではありません';
  rsIsNotANumber = ' が数ではありません';
  rsTheSheetHasNoContent = 'シートの内容がありません';
  rsThereIsNoStyle = '書式が 1 つもありません';
  rsHasNoNumber = ' に数がありません';
  rsUnknownKind = ' の種類「';
  rsMsg2 = '」が分かりません';
  rsKey = 'キー「';
  rsIsNotAnInteger2 = '」が整数ではありません';
  rsColumnIsOutOfRange = ' の列が範囲外です';
  rsRowIsOutOfRange = ' の行が範囲外です';
  rsNotACxlsFile = '.cxls のファイルではありません';
  rsTheCxlsContentIsNotValid = '.cxls の中身が正しくありません';
  rsNotACXSheetFile = 'CXSheet の形式ではありません';
  rsFileOfANewerVersion = '新しい版（';
  rsMsg3 = '）のファイルです';
  rsThereIsNoSheet = 'シートが 1 枚もありません';
  rsADefinedNameIsNotValid = '名前の定義が正しくありません';
  rsFormulasUnsupportedReferencesOr = '式（未対応の参照・形）';
  rsFormulasUnsupportedFunctions = '式（未対応の関数）';
  rsSheetName = 'シート名「';
  rsIsNotValid = '」が正しくありません';
  rsTheExtension = '拡張子「';
  rsIsNotSupportedCxlsXlsxXls = '」は扱えません（.cxls・.xlsx・.xls・.ods・.csv・.html・.md・.wiki）';
  rsMsg4 = '：' + '';
  rsMsg5 = '（' + '';
  rsMsg6 = '）' + '';
  rsCannotReadAsXlsxZip = 'xlsx（zip）として読めません：';
  rsCannotReadAsXML = ' が XML として読めません：';
  rsGradientFillReplacedByASolid = 'グラデーションの塗りつぶし（1 色目の塗りつぶしに直した）';
  rsLocaleDependentBuiltInNumberFormat = 'ロケールで変わる組み込みの表示形式（標準にした）';
  rsSheetProtectionPasswordNewFormat = 'シートの保護のパスワード（新しい形式。パスワードなしの保護にした）';
  rsDataValidation = '入力規則';
  rsTables = '表（テーブル）';
  rsFilters = 'フィルター';
  rsSplitPanesNotFrozen = '分割（固定でないウィンドウ枠）';
  rsRichTextFormattingPartial = 'リッチテキストの書式（文字の一部だけの書式）';
  rsPicturesChartsAndShapes = '図・グラフ・図形';
  rsComments = 'コメント';
  rsSharedFormulasThatCouldNotBe = '共有数式の展開失敗（親のセルだけ式。ほかは結果だけの値にした）';
  rsHyperlinksUnknownTarget = 'ハイパーリンク（リンク先が分からない）';
  rsConditionalFormattingSomeTypes = '条件付き書式（一部の種類）';
  rsArrayFormulasWithAnInvalidRange = '配列数式の範囲が正しくない（アンカーだけ持つ）';
  rsIsMissing2 = ' がありません';
  rsXlWorkbookXmlIsMissingNot = 'xl/workbook.xml がありません。xlsx ではありません';
  rsPivotTables = 'ピボットテーブル';
  rsMacros = 'マクロ';
  rsCharts = 'グラフ';
  rsCannotReadAsOdsZip = 'ods（zip）として読めません：';
  rsContentXmlIsMissingNotAn = 'content.xml がありません。ods ではありません';
  rsNotASpreadsheetDocument = '表計算の文書ではありません';
  rsSheetProtectionPasswordSHAEtc = 'シートの保護のパスワード（SHA など。パスワードなしの保護にした）';
  rsReferencesToOtherFiles = 'ほかのファイルへの参照';
  rsBrokenXlsOLE2CompoundFile = 'xls（OLE2 の複合ファイル）の形が正しくありません';
  rsNotAnXlsFileOLE2Compound = 'xls（OLE2 の複合ファイル）ではありません';
  rsCellsOutsideTheXlsSizeRows = 'xls の大きさ（65536 行・256 列）の外のセル（書かなかった）';
  rsFormulasThatXlsCannotHoldOnly = 'xls に書けない式（結果の値だけを書いた）';
  rsConditionalFormatsThatXlsCannot = 'xls に書けない条件付き書式（上位・平均・重複・一意・カラースケール・データバー・アイコンセットなど）';
  rsTextsLongerThanCharactersTruncated = '32767 文字を超える文字（切り詰めた）';
  rsPicturesNotSupportedInXls = '画像（xls に書けない）';
  rsDefinedNamesThatXlsCannotHold = 'xls に書けない名前の定義（中身を書かなかった）';
  rsTheXlsStringTableEndsToo = 'xls の文字の表が途中で終わっています';
  rsXlsFilesOlderThanExcelBIFF5 = 'Excel 5.0/95 より前の形式（BIFF5 など）の xls は読めません（Excel 97〜2003 の形式で保存してください）';
  rsTheXlsFileHasNoWorkbook = 'xls のブック（Workbook のストリーム）がありません';
  rsTheXlsWorkbookHasNoBOF = 'xls のブックの始まり（BOF）がありません';
  rsEncryptedPasswordProtectedXlsFiles = '暗号化（パスワードで保護）された xls は読めません';
  rsTheXlsFileHasNoWorksheet = 'xls に、読めるワークシートがありません';
  rsChartSheetsAndMacroSheetsNot = 'グラフのシート・マクロのシート（読まなかった）';
  rsFormulasThatCouldNotBeRead = '読めない式（結果の値だけにした）';
  rsDefinedNamesThatCouldNotBe = '読めない名前の定義（読まなかった）';
  rsConditionalFormattingNotSupported = '条件付き書式（HTML に書けない）';
  rsFillPatternsDiagonalBordersAnd = '塗りつぶしの模様・斜めの罫線・縮小の書式（HTML に書けない）';
  rsSheetProtectionNotSupportedInHTML = 'シートの保護（HTML に書けない）';
  rsPicturesOutsideTheTableOrInside = '画像（表の外・結合の中のセル。HTML に書けない）';
  rsCannotReadTheFile = 'ファイルを読めません：';
  rsTheMarkdownFileHasNoTable = 'Markdown に表（頭の行と区切りの行 |---|）がありません';
  rsTheWikiTextHasNoTable = 'Wiki の文書に表（{| から |} まで）がありません';
  rsTheHTMLFileHasNoTable = 'HTML に表（<table>）がありません';
  rsFormattingOfPartOfTheText = '文字の一部の書式（印を消した）';
  rsPicturesImgUnreadable = '図・画像（<img>。読めないもの）';
  rsCellsOutsideTheSheet = 'シートに入らないセル';
  rsTablesInsideATableReadAs = '表の中の表（別のシートにした）';
  rsFormulasWrittenAsValues = '式（値で書いた）';
  rsRichTextWrittenAsPlainText = 'リッチテキスト（文字だけ書いた）';
  rsFillPatternsDiagonalBordersAnd2 = '塗りつぶしの模様・斜めの罫線・縮小の書式（Wiki に書けない）';
  rsFormattingMarkdownKeepsOnlyBold = '書式（Markdown に書けない。太字・斜体・取り消し線・列の配置のほか）';
  rsLinksInsideTheWorkbookWrittenAs = 'ブックの中へのリンク（文字だけ書いた）';

procedure TCsXlsxPartReader.Skipped(const AItem: string);
begin
end;

const
  CsClWhite = TCsColor($FFFFFF);

{ 保存する形式の行の上限を、シートが超えていないか（超えていれば ECsTooLarge）。
  行の上限を広げたとき（CsSetRowLimit）の、xlsx・ods の保存で使う。xls は、前から、外のセルを書かずに報告する。
  上限のない .cxls・CSV では使わない }
procedure CsCheckFormatRows(const ASheets: TCsSheetList; AMaxRows: Integer; const AFormat: string);
var
  I: Integer;
  U: TCsRange;
begin
  for I := 0 to High(ASheets) do
  begin
    if ASheets[I] = nil then Continue;
    U := ASheets[I].UsedRange;
    if (U.Row2 >= 0) and (U.Row2 >= AMaxRows) then
      raise ECsTooLarge.Create(Format(rsSheetSHasDRowsWhich,
        [ASheets[I].Name, U.Row2 + 1, AFormat, AMaxRows]));
  end;
end;

function CsColorToRGB(AColor: TCsColor): TCsColor;
begin
  if Assigned(CsColorToRGBHook) then Result := CsColorToRGBHook(AColor)
  else Result := AColor and $FFFFFF;
end;

{ Double を、ビット単位で戻る、いちばん短い 10 進の文字（有効数字 15〜17 桁）にする。
  FPC の Format の %g は、15 桁までなので、Str で、桁を指定して作る }
function CsFloatText(AValue: Double): string;
var
  W, E, P, I, Code: Integer;
  S, M, Dg, T: string;
  X, Back: Double;
  A, B: Int64;
  Neg: Boolean;
begin
  Result := '0';
  if IsNan(AValue) or IsInfinite(AValue) then Exit;
  Move(AValue, A, 8);
  if AValue = 0 then
  begin
    if A <> 0 then Result := '-0';
    Exit;
  end;
  Neg := AValue < 0;
  X := Abs(AValue);
  for W := 21 to 23 do
  begin
    Str(X:W, S);
    S := Trim(S);
    P := Pos('E', S);
    if P = 0 then Continue;
    M := Copy(S, 1, P - 1);
    E := StrToIntDef(Copy(S, P + 1, MaxInt), 0);
    Dg := StringReplace(M, '.', '', []);
    while (Length(Dg) > 1) and (Dg[Length(Dg)] = '0') do Delete(Dg, Length(Dg), 1);
    if (E >= 0) and (E <= 20) then
    begin
      if Length(Dg) <= E + 1 then T := Dg + StringOfChar('0', E + 1 - Length(Dg))
      else T := Copy(Dg, 1, E + 1) + '.' + Copy(Dg, E + 2, MaxInt);
    end
    else if (E < 0) and (E >= -6) then T := '0.' + StringOfChar('0', -E - 1) + Dg
    else
    begin
      T := Copy(Dg, 1, 1);
      if Length(Dg) > 1 then T := T + '.' + Copy(Dg, 2, MaxInt);
      T := T + 'E' + IntToStr(E);
    end;
    if Neg then T := '-' + T;
    Result := T;
    Val(T, Back, Code);
    Move(Back, B, 8);
    if (Code = 0) and (A = B) then Exit;
  end;
end;

{ 数を、ビット単位で同じに戻せる文字にする（戻らなければ、16 進：x＋16 桁。保存形式・クリップボード用） }
function CsNumToStr(AValue: Double): string;
var
  Back: Double;
  A, B: Int64;
begin
  Result := CsFloatText(AValue);
  if CsTryFloat(Result, Back) then
  begin
    Move(AValue, A, 8);
    Move(Back, B, 8);
    if A = B then Exit;
  end;
  Move(AValue, A, 8);
  Result := 'x' + IntToHex(A, 16);
end;

function CsStrToNum(const S: string; out AValue: Double): Boolean;
var
  A: Int64;
begin
  if (Length(S) = 17) and (S[1] = 'x') then
  begin
    Result := TryStrToInt64('$' + Copy(S, 2, 16), A);
    if Result then Move(A, AValue, 8);
  end
  else
    Result := CsTryFloat(S, AValue);
end;


{ リッチテキスト（段階 F9）の JSON：[[開始, 長さ] か [開始, 長さ, {fn, fs, b, i, k, u, vs, fc}], ...] }
function CsRichToJson(const ARuns: TCsRichRuns): TJSONArray;
var
  I: Integer;
  A: TJSONArray;
  O: TJSONObject;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(ARuns) do
  begin
    A := TJSONArray.Create;
    A.Add(ARuns[I].Start);
    A.Add(ARuns[I].Len);
    if ARuns[I].HasFont then
    begin
      O := TJSONObject.Create;
      if ARuns[I].FontName <> '' then O.Add('fn', ARuns[I].FontName);
      if ARuns[I].FontSize > 0 then O.Add('fs', ARuns[I].FontSize);
      if ARuns[I].Bold then O.Add('b', 1);
      if ARuns[I].Italic then O.Add('i', 1);
      if ARuns[I].Strike then O.Add('k', 1);
      if ARuns[I].Underline <> ulNone then O.Add('u', Ord(ARuns[I].Underline));
      if ARuns[I].Script <> fvNormal then O.Add('vs', Ord(ARuns[I].Script));
      if ARuns[I].Color <> CsClDefault then O.Add('fc', Integer(ARuns[I].Color));
      A.Add(O);
    end;
    Result.Add(A);
  end;
end;

function CsRichFromJson(AArr: TJSONArray): TCsRichRuns;
var
  I: Integer;
  A: TJSONArray;
  O: TJSONObject;
  R: TCsRichRun;
begin
  Result := nil;
  SetLength(Result, AArr.Count);
  for I := 0 to AArr.Count - 1 do
  begin
    A := JsArr(AArr[I], 'rich[].runs[]');
    if A.Count < 2 then CsBad('rich[].runs[]' + rsIsTooShort);
    R := CsRichRun(JsInt(A[0], 'rich[].start', 0, MaxInt), JsInt(A[1], 'rich[].len', 0, MaxInt));
    if (A.Count >= 3) and (A[2] is TJSONObject) then
    begin
      O := TJSONObject(A[2]);
      R.HasFont := True;
      R.FontName := O.Get('fn', '');
      R.FontSize := O.Get('fs', 0.0);
      R.Bold := O.Get('b', 0) <> 0;
      R.Italic := O.Get('i', 0) <> 0;
      R.Strike := O.Get('k', 0) <> 0;
      R.Underline := TCsUnderline(EnsureRange(O.Get('u', 0), 0, Ord(High(TCsUnderline))));
      R.Script := TCsFontScript(EnsureRange(O.Get('vs', 0), 0, Ord(High(TCsFontScript))));
      R.Color := TCsColor(O.Get('fc', Integer(CsClDefault)));
    end;
    Result[I] := R;
  end;
end;

function CsStyleToJson(const S: TCsStyle): TJSONObject;
var
  B: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('fn', S.FontName);
  Result.Add('fs', S.FontSize);
  Result.Add('b', Ord(S.Bold));
  Result.Add('i', Ord(S.Italic));
  Result.Add('u', Ord(S.Underline));
  Result.Add('vs', Ord(S.FontScript));
  Result.Add('in', S.Indent);
  Result.Add('sh', Ord(S.ShrinkToFit));
  Result.Add('ro', S.Rotation);
  Result.Add('rd', S.ReadingOrder);
  Result.Add('fp', Ord(S.FillPattern));
  Result.Add('fb', Integer(S.FillBack));
  Result.Add('dg', Ord(S.Diagonal.Style));
  Result.Add('dc', Integer(S.Diagonal.Color));
  Result.Add('du', Ord(S.DiagUp));
  Result.Add('dd', Ord(S.DiagDown));
  Result.Add('ul', Ord(S.Unlocked));
  Result.Add('fh', Ord(S.FormulaHidden));
  Result.Add('k', Ord(S.Strike));
  Result.Add('fc', Integer(S.FontColor));
  Result.Add('fl', Integer(S.FillColor));
  Result.Add('ha', Ord(S.HAlign));
  Result.Add('va', Ord(S.VAlign));
  Result.Add('w', Ord(S.Wrap));
  Result.Add('nc', Ord(S.NumCategory));
  Result.Add('nf', S.NumFormat);
  B := TJSONArray.Create;
  for I := 0 to 3 do
  begin
    B.Add(Ord(S.Borders[I].Style));
    B.Add(Integer(S.Borders[I].Color));
  end;
  Result.Add('bd', B);
end;

function CsJsonToStyle(O: TJSONObject): TCsStyle;
var
  B: TJSONArray;
  I: Integer;
begin
  Result := CsDefaultStyle;
  Result.FontName := O.Get('fn', '');
  Result.FontSize := O.Get('fs', 0.0);
  Result.Bold := O.Get('b', 0) <> 0;
  Result.Italic := O.Get('i', 0) <> 0;
  Result.Underline := TCsUnderline(EnsureRange(O.Get('u', 0), 0, Ord(High(TCsUnderline))));
  Result.FontScript := TCsFontScript(EnsureRange(O.Get('vs', 0), 0, Ord(High(TCsFontScript))));
  Result.Indent := EnsureRange(O.Get('in', 0), 0, 250);
  Result.ShrinkToFit := O.Get('sh', 0) <> 0;
  Result.Rotation := EnsureRange(O.Get('ro', 0), 0, 255);
  Result.ReadingOrder := EnsureRange(O.Get('rd', 0), 0, 2);
  Result.FillPattern := TCsFillPattern(EnsureRange(O.Get('fp', 0), 0, Ord(High(TCsFillPattern))));
  Result.FillBack := TCsColor(O.Get('fb', Integer(CsClNone)));
  Result.Diagonal.Style := TCsLineStyle(EnsureRange(O.Get('dg', 0), 0, Ord(High(TCsLineStyle))));
  Result.Diagonal.Color := TCsColor(O.Get('dc', Integer(CsClBlack)));
  Result.DiagUp := O.Get('du', 0) <> 0;
  Result.DiagDown := O.Get('dd', 0) <> 0;
  Result.Unlocked := O.Get('ul', 0) <> 0;
  Result.FormulaHidden := O.Get('fh', 0) <> 0;
  Result.Strike := O.Get('k', 0) <> 0;
  Result.FontColor := TCsColor(O.Get('fc', Integer(CsClDefault)));
  Result.FillColor := TCsColor(O.Get('fl', Integer(CsClNone)));
  Result.HAlign := TCsHAlign(EnsureRange(O.Get('ha', 0), 0, Ord(High(TCsHAlign))));
  Result.VAlign := TCsVAlign(EnsureRange(O.Get('va', 2), 0, Ord(High(TCsVAlign))));
  Result.Wrap := O.Get('w', 0) <> 0;
  Result.NumCategory := TCsNumCategory(EnsureRange(O.Get('nc', 0), 0, Ord(High(TCsNumCategory))));
  Result.NumFormat := O.Get('nf', '');
  B := O.Get('bd', TJSONArray(nil));
  if (B <> nil) and (B.Count >= 8) then
    for I := 0 to 3 do
    begin
      Result.Borders[I].Style := TCsLineStyle(EnsureRange(B.Integers[I * 2], 0, Ord(High(TCsLineStyle))));
      Result.Borders[I].Color := TCsColor(B.Integers[I * 2 + 1]);
    end;
end;


{ xlsx の `_xlfn.` の接頭辞を除く }
function XlSingleToAt(const S: string): string; forward;
function OdTextRaw(const S: string): string; forward;      // uCsDataFile_ods.inc

{ xlsx の古い式に @ を補うための、関数の登録の表（読み込み・書き出しで、使う） }
var
  GLegacyReg: TCsfFuncRegistry = nil;

function XlLegacyReg: TCsfFuncRegistry;
begin
  if GLegacyReg = nil then
  begin
    GLegacyReg := TCsfFuncRegistry.Create;
    CsfRegisterPhase1(GLegacyReg);
    CsfRegisterPhase2(GLegacyReg);
    CsfRegisterPhase3(GLegacyReg);
    CsfRegisterPhase4(GLegacyReg);
    CsfRegisterPhase5(GLegacyReg);
    CsfRegisterPhase6(GLegacyReg);
    CsfRegisterPhase7(GLegacyReg);
    CsfRegisterPhase8(GLegacyReg);
    CsfRegisterPhase9(GLegacyReg);
    CsfRegisterPhase10(GLegacyReg);
    CsfRegisterPhase11(GLegacyReg);
    CsfRegisterPhase12(GLegacyReg);
    CsfRegisterPhase13(GLegacyReg);
    CsfRegisterPhase14(GLegacyReg);
  end;
  Result := GLegacyReg;
end;

{ 古い式（動的配列の印のない式）を、動的配列の式に直す：範囲を、1 つの値の場所に置く式に、@ を補う }
function XlLegacyFix(const S: string): string;
var
  Ch: Boolean;
begin
  Result := S;
  if (Pos(':', S) = 0) and (Pos('INDEX', UpperCase(S)) = 0) and (Pos('OFFSET', UpperCase(S)) = 0) and
     (Pos('INDIRECT', UpperCase(S)) = 0) then Exit;
  Result := CsfLegacyToDynamic(S, XlLegacyReg, Ch);
end;

{ 動的配列の印（cm）を付けるべき式か：配列になりうる式 }
function XlNeedsDynamic(const ARaw: string): Boolean;
var
  Ch: Boolean;
  U: string;
begin
  Result := (Pos('{', ARaw) > 0) or (Pos('#', ARaw) > 0);
  if Result then Exit;
  U := UpperCase(ARaw);
  Result := (Pos('SEQUENCE(', U) > 0) or (Pos('SORT(', U) > 0) or (Pos('SORTBY(', U) > 0) or (Pos('FILTER(', U) > 0) or
    (Pos('UNIQUE(', U) > 0) or (Pos('TRANSPOSE(', U) > 0) or (Pos('RANDARRAY(', U) > 0) or (Pos('HSTACK(', U) > 0) or
    (Pos('VSTACK(', U) > 0) or (Pos('TAKE(', U) > 0) or (Pos('DROP(', U) > 0) or (Pos('CHOOSECOLS(', U) > 0) or
    (Pos('CHOOSEROWS(', U) > 0) or (Pos('TOCOL(', U) > 0) or (Pos('TOROW(', U) > 0) or (Pos('EXPAND(', U) > 0) or
    (Pos('TEXTSPLIT(', U) > 0) or (Pos('WRAPROWS(', U) > 0) or (Pos('WRAPCOLS(', U) > 0) or (Pos('TREND(', U) > 0) or
    (Pos('FREQUENCY(', U) > 0) or (Pos('MAP(', U) > 0) or (Pos('REDUCE(', U) > 0) or (Pos('SCAN(', U) > 0) or
    (Pos('BYROW(', U) > 0) or (Pos('BYCOL(', U) > 0) or (Pos('MAKEARRAY(', U) > 0);
  if Result then Exit;
  U := UpperCase(ARaw);
  if (Pos(':', ARaw) = 0) and (Pos('INDEX', U) = 0) and (Pos('INDIRECT', U) = 0) and (Pos('OFFSET', U) = 0) then Exit;
  CsfLegacyToDynamic(ARaw, XlLegacyReg, Ch);
  Result := Ch;
end;

{ `_xlfn.LET(名前, 値, …)`・`_xlfn.LAMBDA(引数, …, 計算)` の中の名前に、`_xlpm.` を付ける
  （文字の中・組み込みの関数の名前は、そのまま。LET・LAMBDA の名前の関数の呼び出し `f(3)` は、付ける） }
function XlPrefixLet(const S: string): string;

  { 文字の中を飛ばして、対応する ) の位置（なければ 0） }
  function MatchClose(const T: string; AOpen: Integer): Integer;
  var
    D, K: Integer;
  begin
    D := 0;
    K := AOpen;
    while K <= Length(T) do
    begin
      if T[K] = '"' then
      begin
        Inc(K);
        while (K <= Length(T)) and not ((T[K] = '"') and not ((K < Length(T)) and (T[K + 1] = '"'))) do
        begin
          if T[K] = '"' then Inc(K);
          Inc(K);
        end;
      end
      else if T[K] = '(' then Inc(D)
      else if T[K] = ')' then
      begin
        Dec(D);
        if D = 0 then Exit(K);
      end;
      Inc(K);
    end;
    Result := 0;
  end;

  { 引数の始めの位置を、最上位のカンマごとに、集める }
  procedure SplitArgs(const T: string; var Starts: array of Integer; out N: Integer);
  var
    D, K: Integer;
  begin
    N := 1;
    Starts[0] := 1;
    D := 0;
    K := 1;
    while K <= Length(T) do
    begin
      if T[K] = '"' then
      begin
        Inc(K);
        while (K <= Length(T)) and not ((T[K] = '"') and not ((K < Length(T)) and (T[K + 1] = '"'))) do
        begin
          if T[K] = '"' then Inc(K);
          Inc(K);
        end;
      end
      else if T[K] = '(' then Inc(D)
      else if T[K] = ')' then Dec(D)
      else if (T[K] = ',') and (D = 0) and (N <= High(Starts)) then
      begin
        Starts[N] := K + 1;
        Inc(N);
      end;
      Inc(K);
    end;
  end;

  function PrefixIdents(const T: string; const Names: array of string): string;
  var
    I, J, K: Integer;
    Id: string;
    Hit: Boolean;
  begin
    Result := '';
    I := 1;
    while I <= Length(T) do
    begin
      if T[I] = '"' then
      begin
        J := I + 1;
        while (J <= Length(T)) and not ((T[J] = '"') and not ((J < Length(T)) and (T[J + 1] = '"'))) do
        begin
          if T[J] = '"' then Inc(J);
          Inc(J);
        end;
        Result := Result + Copy(T, I, J - I + 1);
        I := J + 1;
      end
      else if T[I] in ['A'..'Z', 'a'..'z', '_'] then
      begin
        J := I;
        while (J <= Length(T)) and (T[J] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do Inc(J);
        Id := Copy(T, I, J - I);
        Hit := False;
        if not ((J <= Length(T)) and (T[J] = '(') and CsfIsFunctionName(CsfAsciiUpper(Id))) then
          for K := 0 to High(Names) do
            if SameText(Names[K], Id) then Hit := True;
        if Hit then Result := Result + '_xlpm.' + Id else Result := Result + Id;
        I := J;
      end
      else
      begin
        Result := Result + T[I];
        Inc(I);
      end;
    end;
  end;

  { Key の関数ごとに、名前を集めて付ける。ALet：名前は 1 つおき（最後は除く）。でなければ、最後を除く全部 }
  procedure DoKey(var Res: string; const Key: string; ALet: Boolean);
  var
    P, Q, N, K, E, P0: Integer;
    Inner, Nm: string;
    Starts: array of Integer;
    Names: array of string;
  begin
    P0 := 1;
    while True do
    begin
      K := Pos(Key, Copy(Res, P0, MaxInt));
      if K = 0 then Break;
      P := P0 + K - 1;
      Q := MatchClose(Res, P + Length(Key) - 1);
      if Q = 0 then Break;
      Inner := Copy(Res, P + Length(Key), Q - P - Length(Key));
      SetLength(Starts, 260);
      SplitArgs(Inner, Starts, N);
      SetLength(Names, 0);
      K := 0;
      while K < N - 1 do
      begin
        if K + 1 < N then E := Starts[K + 1] - 2 else E := Length(Inner);
        Nm := Trim(Copy(Inner, Starts[K], E - Starts[K] + 1));
        if SameText(Copy(Nm, 1, 6), '_xlpm.') then Delete(Nm, 1, 6);   // 外の LET で、付けたもの
        SetLength(Names, Length(Names) + 1);
        Names[High(Names)] := Nm;
        if ALet then Inc(K, 2) else Inc(K);
      end;
      Res := Copy(Res, 1, P + Length(Key) - 1) + PrefixIdents(Inner, Names) + Copy(Res, Q, MaxInt);
      P0 := P + Length(Key);
    end;
  end;

begin
  Result := S;
  DoKey(Result, '_xlfn.LET(', True);
  DoKey(Result, '_xlfn.LAMBDA(', False);
end;

{ `_xlfn.ANCHORARRAY(X)` → `X#` }
function XlAnchorToHash(const S: string): string;
const
  Key = '_XLFN.ANCHORARRAY(';
var
  P, J, D, K: Integer;
  Inner: string;
begin
  Result := S;
  P := Pos(Key, UpperCase(Result));
  while P > 0 do
  begin
    J := P + Length(Key) - 1;
    D := 0;
    K := J;
    while K <= Length(Result) do
    begin
      if Result[K] = '(' then Inc(D)
      else if Result[K] = ')' then
      begin
        Dec(D);
        if D = 0 then Break;
      end;
      Inc(K);
    end;
    if K > Length(Result) then Break;
    Inner := Copy(Result, J + 1, K - J - 1);
    Result := Copy(Result, 1, P - 1) + Inner + '#' + Copy(Result, K + 1, MaxInt);
    P := Pos(Key, UpperCase(Result));
  end;
end;

{ `X#` → `_xlfn.ANCHORARRAY(X)`（文字の中・エラー定数は、そのまま） }
function XlHashToAnchor(const S: string): string;
var
  I, J, St: Integer;
  Q: Boolean;
begin
  Result := S;
  if Pos('#', S) = 0 then Exit;
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '"' then
    begin
      J := I + 1;
      while J <= Length(S) do
      begin
        if S[J] = '"' then
        begin
          if (J < Length(S)) and (S[J + 1] = '"') then Inc(J) else Break;
        end;
        Inc(J);
      end;
      Result := Result + Copy(S, I, J - I + 1);
      I := J + 1;
    end
    else if (S[I] = '#') and (I > 1) and (S[I - 1] in ['A'..'Z', 'a'..'z', '0'..'9', '$']) and
            ((I = Length(S)) or not (S[I + 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '!'])) then
    begin
      { 直前の参照（シート名つき）を、さかのぼって、取り出す }
      St := Length(Result);
      Q := False;
      while St >= 1 do
      begin
        if Result[St] = '''' then Q := not Q
        else if not Q and not (Result[St] in ['A'..'Z', 'a'..'z', '0'..'9', '$', '_', '.', '!']) then Break;
        Dec(St);
      end;
      Inc(St);
      Result := Copy(Result, 1, St - 1) + '_xlfn.ANCHORARRAY(' + Copy(Result, St, MaxInt) + ')';
      Inc(I);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

function XlStripXlfn(const S: string): string;
begin
  Result := S;
  if Pos('_xlfn.', LowerCase(Result)) = 0 then Exit;
  Result := XlSingleToAt(Result);
  Result := XlAnchorToHash(Result);
  Result := StringReplace(Result, '_xlpm.', '', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '_xlfn._xlws.', '', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '_xlfn.', '', [rfReplaceAll, rfIgnoreCase]);
end;

{ `@` の対象（参照・関数の呼び出し・名前）の終わりの次の位置。S[AStart] が、対象の最初 }
function XlAtOperandEnd(const S: string; AStart: Integer): Integer;
var
  J, D: Integer;
begin
  J := AStart;
  if (J <= Length(S)) and (S[J] = '''') then
  begin
    Inc(J);
    while J <= Length(S) do
    begin
      if S[J] = '''' then
      begin
        if (J < Length(S)) and (S[J + 1] = '''') then Inc(J) else Break;
      end;
      Inc(J);
    end;
    Inc(J);
  end;
  while (J <= Length(S)) and (S[J] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.', '$', '!', ':']) do Inc(J);
  if (J <= Length(S)) and (S[J] = '(') then
  begin
    D := 0;
    while J <= Length(S) do
    begin
      if S[J] = '"' then
      begin
        Inc(J);
        while (J <= Length(S)) and not ((S[J] = '"') and not ((J < Length(S)) and (S[J + 1] = '"'))) do
        begin
          if (S[J] = '"') then Inc(J);
          Inc(J);
        end;
      end
      else if S[J] = '(' then Inc(D)
      else if S[J] = ')' then
      begin
        Dec(D);
        if D = 0 then begin Inc(J); Break; end;
      end;
      Inc(J);
    end;
  end;
  Result := J;
end;

{ `@X` → `_xlfn.SINGLE(X)`（文字の中は、そのまま。`@(…)` は、かっこの中を、そのまま） }
function XlAtToSingle(const S: string): string;
var
  I, J: Integer;
begin
  Result := '';
  if Pos('@', S) = 0 then begin Result := S; Exit; end;
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '"' then
    begin
      J := I + 1;
      while J <= Length(S) do
      begin
        if S[J] = '"' then
        begin
          if (J < Length(S)) and (S[J + 1] = '"') then Inc(J) else Break;
        end;
        Inc(J);
      end;
      Result := Result + Copy(S, I, J - I + 1);
      I := J + 1;
    end
    else if S[I] = '@' then
    begin
      if (I < Length(S)) and (S[I + 1] = '(') then
      begin
        J := XlAtOperandEnd(S, I + 1);
        Result := Result + '_xlfn.SINGLE' + XlAtToSingle(Copy(S, I + 1, J - I - 1));
      end
      else
      begin
        J := XlAtOperandEnd(S, I + 1);
        Result := Result + '_xlfn.SINGLE(' + XlAtToSingle(Copy(S, I + 1, J - I - 1)) + ')';
      end;
      I := J;
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

{ `_xlfn.SINGLE(X)` → `@X`（複雑な X は `@(X)`） }
function XlSingleToAt(const S: string): string;
const
  Key = '_XLFN.SINGLE(';
var
  P, J, D, K: Integer;
  Inner: string;
  Simple: Boolean;
begin
  Result := S;
  P := Pos(Key, UpperCase(Result));
  while P > 0 do
  begin
    J := P + Length(Key) - 1;      // ( の位置
    D := 0;
    K := J;
    while K <= Length(Result) do
    begin
      if Result[K] = '(' then Inc(D)
      else if Result[K] = ')' then
      begin
        Dec(D);
        if D = 0 then Break;
      end;
      Inc(K);
    end;
    if K > Length(Result) then Break;
    Inner := Copy(Result, J + 1, K - J - 1);
    Simple := XlAtOperandEnd(Inner, 1) = Length(Inner) + 1;
    if Simple then Inner := '@' + Inner else Inner := '@(' + Inner + ')';
    Result := Copy(Result, 1, P - 1) + Inner + Copy(Result, K + 1, MaxInt);
    P := Pos(Key, UpperCase(Result));
  end;
end;

{ 新しい関数の名前に、`_xlfn.` を付ける（文字の中は、そのまま） }
function XlAddXlfn(const S: string): string;
var
  I, J: Integer;
  Id: string;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '"' then
    begin
      J := I + 1;
      while J <= Length(S) do
      begin
        if S[J] = '"' then
        begin
          if (J < Length(S)) and (S[J + 1] = '"') then Inc(J) else Break;
        end;
        Inc(J);
      end;
      Result := Result + Copy(S, I, J - I + 1);
      I := J + 1;
    end
    else if S[I] in ['A'..'Z', 'a'..'z', '_'] then
    begin
      J := I;
      while (J <= Length(S)) and (S[J] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do Inc(J);
      Id := Copy(S, I, J - I);
      if (J <= Length(S)) and (S[J] = '(') and CsfNeedsXlfn(UpperCase(Id)) then
      begin
        if (UpperCase(Id) = 'SORT') or (UpperCase(Id) = 'FILTER') then Result := Result + '_xlfn._xlws.'
        else Result := Result + '_xlfn.';
      end;
      { JIS は、ファイルの中では DBCS（英語の名前） }
      if (J <= Length(S)) and (S[J] = '(') and (UpperCase(Id) = 'JIS') then Id := 'DBCS';
      Result := Result + Id;
      I := J;
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;


{$I uCsDataFile_json.inc}
{$I uCsDataFile_csv.inc}
{$I uCsDataFile_book.inc}
{$I uCsDataFile_xlsxw.inc}
{$I uCsDataFile_xlsxr.inc}
{$I uCsDataFile_xlsxr2.inc}
{$I uCsDataFile_ods.inc}
{$I uCsDataFile_xls.inc}
{$I uCsDataFile_html.inc}
{$I uCsDataFile_mdwiki.inc}

finalization
  FreeAndNil(GLegacyReg);

end.
