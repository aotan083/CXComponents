{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：式のセルの表・依存・再計算。画面なしで動く。
  変わったセルの依存先に印を付け（ダーティ）、依存の順に、必要なものだけを計算する（再帰しない）。
  設計書：docs\TCsFormula_Design.md 5 章 }
unit uCsfEngine;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Generics.Collections, uCsfTypes, uCsfParse, uCsfCompile, uCsfHost, uCsfEval,
  uCsfFuncs1, uCsfFuncs2, uCsfFuncs3, uCsfFuncs4, uCsfFuncs5, uCsfFuncs6, uCsfFuncs7, uCsfFuncs8, uCsfFuncs9, uCsfFuncs10, uCsfFuncs11, uCsfFuncs12, uCsfFuncs13, uCsfFuncs14, uCsfDeps, uCsfRefs, uCsfLookup;

type
  TCsfCalcMode = (cmAuto, cmManual);

  TCsfRect = record
    Sheet, C1, R1, C2, R2: Integer;
  end;

  { 式のあるセル }
  TCsfFormulaCell = class(TCsfDepCell)
  public
    Sheet, Col, Row: Integer;
    Comp: TCsfCompiled;
    Source: string;                 // 打たれた式の文字（先頭 =）
    Singles: array of Int64;        // 参照する単独のセル（CsfDepKey）
    Rects: array of TCsfRect;       // 参照する範囲
    Volatile: Boolean;
    InVolList: Boolean;
    UsesHost: Boolean;              // ホストの状態（行の非表示など）に依存する関数を含む
    InHostList: Boolean;
    InUnresList: Boolean;
    Unres: Integer;                 // 未解決（未登録の関数・名前・存在しないシート）の数
    Pending: Boolean;               // 計算の順番を待っている（ダーティ）
    Need: Boolean;                  // 入力が変わった（評価が要る）
    Circ: Boolean;
    Visiting: Boolean;
    DoneRound: Integer;
    SpillRows, SpillCols: Integer;  // いまの、こぼれ出しの大きさ（こぼれていなければ 0）
    FixedRows, FixedCols: Integer;  // 固定の大きさのアンカー（古い配列数式）。0 なら動的
    PrevArr: ICsfArr;               // 前の結果の配列（同じなら、子を書き直さない）
    Trig: TCsfRect;                 // 広げようとした範囲（トリガー専用の依存に、登録したもの）
    HasTrig: Boolean;
    InRedo: Boolean;
    Names: array of string;         // 使う名前（大文字。名前の中の名前も。未定義も）
    KeepGen: Integer;               // A2：構造の編集で、値が変わらないと決めた印（FKeepGen と同じで、窓が開いている間、計算待ちにしない）
    HasSpillRef: Boolean;           // こぼれの参照（A1#）を含む（並べて計算しない）
    ParGen: Integer;                // マルチコア：層を決めた印（FParGen と同じなら、ParLevel は今回の値）
    ParLevel: Integer;              // マルチコア：層（0 から）。-1 は調べている途中、-2 は逐次だけ
  end;

  { 段階 P2：構造の編集で、文字が変わった式（新しい位置） }
  TCsfShiftChange = record
    Sheet, Col, Row: Integer;
    Source: string;
  end;
  TCsfShiftChanges = array of TCsfShiftChange;

  { 段階 P2：写した先に置く式の、コンパイルの結果の控え（同じ文字なら、解析を省く） }
  TCsfHint = record
    Comp: TCsfCompiled;
    Text: string;
  end;

  { 名前の定義（E15） }
  TCsfName = class
  public
    Name: string;                   // 定義したときの書き方
    Key: string;                    // 大文字
    Scope: Integer;                 // -1 = ブック全体、0 から = そのシートだけ
    Text: string;                   // 定義（先頭 =。参照には、シート名つき）
    Comp: TCsfCompiled;             // A1 から見た相対の形。解けない定義（読み込みで、持つだけ）は nil
    Hidden: Boolean;
  end;

  TCsfEngine = class
  private
    FHost: TCsfHost;
    FEv: TCsfEvaluator;
    FPool: TCsfCompilePool;
    FCells: specialize TDictionary<Int64, TCsfFormulaCell>;
    FOwned: Classes.TList;
    FIndex: TCsfDepIndex;
    FPending: Classes.TList;
    FColLists: specialize TDictionary<Int64, Classes.TList>;   // (シート, 列) ごとの、式のセル（死んだものも含む。走査のとき、つめる）
    FQueue: Classes.TList;
    FTmp: Classes.TList;
    FVolList: Classes.TList;
    FHostList: Classes.TList;       // UsesHost の式
    FUnresList: Classes.TList;
    FStackCell: array of TCsfFormulaCell;
    FStackState: array of Integer;
    FSp: Integer;
    FMode: TCsfCalcMode;
    FUpdateDepth: Integer;
    FKeepGen: Integer;              // A2：構造の編集の番号
    FKeepOn: Boolean;               // A2：値が変わらない式を、計算待ちにしない窓（いちばん外の EndUpdate で閉じる）
    FPlaceKeep: Boolean;            // A2：いま置く式は、値が変わらない
    FRound: Integer;
    FInCalc: Boolean;
    FChangedAny: Boolean;
    FEvalCount: Int64;
    FSpillOwner: specialize TDictionary<Int64, TCsfFormulaCell>;   // 子 → アンカー
    FHints: specialize TDictionary<Int64, TCsfHint>;                // 段階 P2：位置 → 写した式の控え
    FRedo: Classes.TList;
    FRippling: Boolean;
    FNest: Integer;                 // EnsureRange の入れ子の深さ（上限 128）
    FBase: Integer;                 // いまの入れ子の、スタックの底
    FNeedSecond: Boolean;           // 深さの上限を超えた：揮発の式を、もう 1 回計算する
    FNames: Classes.TList;          // TCsfName（定義した順）
    FNameMap: specialize TDictionary<string, TCsfName>;   // 範囲:大文字 → 名前
    FNameDepth: Integer;            // 名前の評価の入れ子（上限 32）
    { マルチコアの 2 段目（設計書 5.4）：層に分けて、独立した式を並べて計算する }
    FCollect: Boolean;              // Consider が、積まずに、前の式を集める（層を決めるとき）
    FParGen: Integer;
    FParEdges: array of TCsfFormulaCell;   // 集めた前の式（深さ優先の途中の分だけ）
    FParEdgeN: Integer;
    FParMax: Integer;               // 集めるとき：もう層の決まった前の式の、いちばん深い層（-2 は逐次だけの前がある）
    FParStk: array of TCsfFormulaCell;
    FParStkE: array of Integer;     // その式の、集めた前の式の始め（-1 は、まだ見ていない）
    FParStkL: array of Integer;     // その式の、層の決まった前の式の、いちばん深い層
    FParJobs: array of TCsfFormulaCell;    // いまの層の、評価する式
    FParJobN: Integer;
    FParRes: array of TCsfValue;    // 働き手が書く結果（式ごとに別の場所）
    FParBad: array of Boolean;      // 逐次へ回す（名前・こぼれの参照・INDIRECT・例外）
    FParNext: LongInt;              // 次に配る塊の番号（InterLockedIncrement）
    FParUse: Integer;               // いまの層で使うスレッドの数（メインを含む）
    FParEvs: array of TCsfEvaluator;       // スレッドごとの評価器（0 はメインのスレッド）
    FParThreads: array of TThread;         // 働き手（1 から）
    FParMxcsr: LongWord;            // メインのスレッドの、浮動小数点の例外の印と丸め（働き手に写す）
    FParRound: LongWord;
    function ParSerialOnly(X: TCsfFormulaCell): Boolean;
    procedure ParLevelOf(ARoot: TCsfFormulaCell);
    procedure ParallelPass;
    procedure ParPrepare(AThreads: Integer);
    procedure ParFree;
    function ParNameBail(const AKey: string; ASheet, ACol, ARow: Integer): TCsfValue;
    function ParSpillBail(ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
    function NameKey(AScope: Integer; const AUpper: string): string;
    function FindName(const AUpper: string; ASheet: Integer): TCsfName;
    function EvalName(const AKey: string; ASheet, ACol, ARow: Integer): TCsfValue;
    function NameRefFn(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
    function HomeSheetName(AScope: Integer): string;
    function CompileDef(const AText: string): TCsfCompiled;
    function StoreName(const AName: string; AScope: Integer; const AText: string; AHidden: Boolean): Boolean;
    procedure NamesChanged(const AUpper: string);
    procedure ReplaceSource(C: TCsfFormulaCell; const AText: string);
    procedure AnalyzeCode(C: TCsfFormulaCell; AComp: TCsfCompiled; ADepth: Integer; var NS, NR: Integer);
    function GetRegistry: TCsfFuncRegistry;
    procedure SetMode(AValue: TCsfCalcMode);
    function GetDynamic: Boolean;
    procedure SetDynamic(AValue: Boolean);
    function CellFor(ASheet, ACol, ARow: Integer): TCsfFormulaCell;
    procedure Analyze(C: TCsfFormulaCell);
    procedure Touch(C: TCsfFormulaCell; ANeed: Boolean);
    procedure DrainQueue;
    procedure MarkDependents(ASheet, ACol, ARow: Integer; ANeed: Boolean);
    procedure PushCell(C: TCsfFormulaCell);
    procedure MarkCycle(P: TCsfFormulaCell);
    procedure Consider(P: TCsfFormulaCell);
    function ScanColumns(const R: TCsfRect): Boolean;
    procedure PushPrecedents(X: TCsfFormulaCell);
    procedure PushRect(const R: TCsfRect);
    procedure ResolveLoop(ABase: Integer);
    procedure ResolveCell(ARoot: TCsfFormulaCell);
    procedure EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer);
    procedure EvaluateCell(X: TCsfFormulaCell);
    function StoreResult(X: TCsfFormulaCell; const V: TCsfValue): Boolean;
    function ApplyResult(X: TCsfFormulaCell; const AValue: TCsfValue): Boolean;
    function ApplySpill(X: TCsfFormulaCell; const AArr: ICsfArr): Boolean;
    procedure ReleaseSpill(X: TCsfFormulaCell);
    procedure MarkSpillDeps(ASheet, ACol, ARow: Integer; AExcept: TCsfFormulaCell);
    procedure QueueRedo(P: TCsfFormulaCell);
    procedure SetTrigger(X: TCsfFormulaCell; ACols, ARows: Integer);
    function EvalSpillRange(ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
    function DoSetFormula(ASheet, ACol, ARow: Integer; const AText: string; ARows, ACols: Integer;
      out AErr: TCsfParseError): Boolean;
    { コンパイルした式を、セルに置く（DoSetFormula の、解析のあと） }
    procedure PlaceFormula(ASheet, ACol, ARow: Integer; AComp: TCsfCompiled; const AText: string; ARows, ACols: Integer);
    function SelfRef(C: TCsfFormulaCell): Boolean;
    procedure RunCalc;
    procedure ReResolve;
    procedure AfterChange;
    procedure Flush;
  public
    constructor Create(AHost: TCsfHost);
    destructor Destroy; override;
    { 段階 F4：式（先頭 =）を、セルの位置で計算するだけ（置かない・依存も作らない）。構文の誤りは #VALUE! }
    function EvalAt(ASheet, ACol, ARow: Integer; const AText: string): TCsfValue;
    { 段階 F5（条件付き書式）：式を、(ACol, ARow) から見た相対の形で 1 回コンパイルし（構文の誤りは nil。プールの持ち物で、消さない）、
      各セルの位置で計算する（置かない・依存も作らない。配列は左上の値） }
    function CompileAt(ACol, ARow: Integer; const AText: string): TObject;
    function EvalComp(AComp: TObject; ASheet, ACol, ARow: Integer): TCsfValue;
    { 式（先頭 =）を置く。構文の誤りなら False で、そのセルは元のまま }
    function SetFormula(ASheet, ACol, ARow: Integer; const AText: string; out AErr: TCsfParseError): Boolean;
    { 読み込み用：式と、保存されていた結果。計算しない }
    { 固定の大きさのアンカー（古い配列数式）：結果が足りなければ #N/A・超えれば切る }
    function SetArrayFormula(ASheet, ACol, ARow: Integer; const AText: string; ARows, ACols: Integer;
      out AErr: TCsfParseError): Boolean;
    { アンカーの、いまのこぼれ出しの範囲（アンカー込み）。こぼれていなければ False }
    function SpillRange(ASheet, ACol, ARow: Integer; out ARect: TCsfRect): Boolean;
    { 子のセルの、アンカー。子でなければ False }
    function SpillAnchorOf(ASheet, ACol, ARow: Integer; out AAnchorCol, AAnchorRow: Integer): Boolean;
    { 読み込み用：ホストに、子の値と印が、すでにある。アンカーに、その大きさを知らせる }
    procedure AdoptSpill(ASheet, ACol, ARow, ARows, ACols: Integer; AFixed: Boolean; ARegister: Boolean = True);
    { 固定の大きさか }
    function IsFixedArray(ASheet, ACol, ARow: Integer): Boolean;
    function FixedSize(ASheet, ACol, ARow: Integer; out ARows, ACols: Integer): Boolean;
    function SetFormulaCached(ASheet, ACol, ARow: Integer; const AText: string; const ACached: TCsfValue): Boolean;
    procedure ClearFormula(ASheet, ACol, ARow: Integer);
    { 式の文字は同じでも、セルの中身が入れ替わった（動いてきた・戻った）：結果と依存先を、計算し直す }
    procedure RefreshFormula(ASheet, ACol, ARow: Integer);
    { そのシートの式を、全部外す（シートの削除・読み込みのやり直し）。依存先は、ダーティにする }
    procedure ClearSheet(ASheet: Integer);
    { 式を登録せずに、構文と、登録された関数の引数の数を調べる（入力の拒否に使う） }
    function CheckText(const AText: string; out AErr: TCsfParseError): Boolean;
    { 打たれた式の文字。式がなければ '' }
    function FormulaSource(ASheet, ACol, ARow: Integer): string;
    { 未解決（未登録の関数・名前・存在しないシート）の数 }
    function UnresolvedCount(ASheet, ACol, ARow: Integer): Integer;
    function HasFormula(ASheet, ACol, ARow: Integer): Boolean;
    function FormulaText(ASheet, ACol, ARow: Integer): string;
    { アプリが、定数のセルを書き換えたあとに呼ぶ }
    procedure NotifyChanged(ASheet, ACol, ARow: Integer);
    { 行の非表示・印が変わった（SUBTOTAL・AGGREGATE を、計算し直す） }
    procedure NotifyHiddenChanged(ASheet: Integer);
    { 長方形の中のセルが、まとめて変わった（行・列の挿入と削除で、たくさんのセルが動いた）。
      NotifyChanged を、セル 1 つずつ呼ぶのと同じ（長方形に、こぼれ出しの子がないとき） }
    procedure NotifyRectChanged(ASheet, AC1, AR1, AC2, AR2: Integer);
    procedure BeginUpdate;
    procedure EndUpdate;
    procedure Calculate;
    procedure CalculateFull;
    property CalcMode: TCsfCalcMode read FMode write SetMode;
    { 動的配列か（既定は True）。切り替えると、全部の式を、計算し直す }
    property DynamicArrays: Boolean read GetDynamic write SetDynamic;
    property Host: TCsfHost read FHost;
    property Registry: TCsfFuncRegistry read GetRegistry;
    property Pool: TCsfCompilePool read FPool;
    property EvalCount: Int64 read FEvalCount;
    { ---- 名前の定義（E15） ---- }
    { 名前を定義する（同じ範囲・同じ名前があれば、定義を変える）。ADef は式の文字（先頭の = は、省いてもよい）。
      AScope は -1 = ブック全体、0 から = そのシートだけ。名前の規則・定義の構文に合わなければ False }
    function DefineName(const AName, ADef: string; AScope: Integer = -1): Boolean;
    { 読み込み用：規則を調べずに持つ。解けない定義も、文字のまま持つ（計算では #NAME?） }
    procedure LoadName(const AName, ADef: string; AScope: Integer; AHidden: Boolean);
    function DeleteName(const AName: string; AScope: Integer = -1): Boolean;
    { 名前を変える。使う式の文字も直す（LET の、同じ名前の変数は、直さない） }
    function RenameName(const AOld, ANew: string; AScope: Integer = -1): Boolean;
    { 定義の文字（先頭 =）。なければ '' }
    function NameText(const AName: string; AScope: Integer = -1): string;
    { 定義の文字を、そのまま入れ替える（元に戻す用。規則は調べない）。名前がなければ False }
    function SetNameText(const AName: string; AScope: Integer; const AText: string): Boolean;
    function NameCount: Integer;
    procedure NameAt(AIndex: Integer; out AName: string; out AScope: Integer; out AText: string; out AHidden: Boolean);
    { ASheet の式から見た、その名前の範囲（名前ボックス用）。範囲でなければ False }
    function NameRange(const AName: string; ASheet: Integer; out ARect: TCsfRect): Boolean;
    { 行・列の挿入と削除・シート名の変更などで、名前の定義の参照を直す }
    procedure AdjustNames(const AEdit: TCsfEdit);
    procedure ClearNames;
    { 段階 P2：構造の編集（行・列の挿入と削除・セルのずらし。ekInsertRows〜ekShiftLeft）を、全部の式に当てる。
      式は、コンパイルした木のまま直し、文字を読み直さない。編集したシートの式は、移り先へ動かす（消える範囲の式は、消す）。
      名前の定義は直さない（AdjustNames）。文字が変わった式を、新しい位置で返す（データの式の文字を、揃えるため） }
    function ApplyEdit(const AEdit: TCsfEdit; AHostMoved: Boolean = False): TCsfShiftChanges;
    { A2：ApplyEdit（AHostMoved）の窓を閉じる。ホストは、動いたセルの知らせ（NotifyChanged・RefreshFormula）を
      済ませたら、すぐ呼ぶ（そのあとの書き込みの知らせは、いつもどおり、値の変わらない式にも届く） }
    procedure EndKeep;
    { 段階 P2：セル (ACol, ARow) の式（文字が ASource のもの）を、(ADestCol, ADestRow) に写したときの文字（コピーのずれ。
      CsfTranslateFormula と同じ結果）を、コンパイルした木から作る。式がない・文字が違う・参照がシートの外に出るときは False
      （呼んだ側が、文字で直す）。写した先に、その文字の式を置くとき、解析を省けるよう、控える }
    function TranslatedSource(ASheet, ACol, ARow, ADestCol, ADestRow: Integer; const ASource: string; out AText: string): Boolean;
  end;

var
  { 行・列の挿入と削除の速い道（相対の木を写さない）を使うか。試験で、速い道と、もとの道の結果を比べるため（ふだんは True） }
  CsfFastEdit: Boolean = True;
  CsfFastEditHits: Int64 = 0;          // 速い道を通った式の数（試験で、通ったことを確かめる）
  { A2：構造の編集で、値が変わらない式を、計算し直さない（試験で、両方の道を比べる）と、その式の数 }
  CsfKeepValues: Boolean = True;
  CsfKeepHits: Int64 = 0;
  { マルチコアの 2 段目（設計書 5.4）：並べて計算するか・計算待ちの式がいくつ以上で並べるか・
    層の式がいくつ以上で働き手に配るか（少なければ、メインのスレッドだけで、同じ道を通る）・スレッドの数（0 はコアの数、16 まで） }
  CsfParallel: Boolean = True;
  CsfParallelMin: Integer = 2000;
  CsfParallelLayerMin: Integer = 256;
  CsfParallelThreads: Integer = 0;
  { 試験・計測用：並べた道で計算した式の数・逐次へ回した数（数は、メインのスレッドが足す） }
  CsfParallelEvals: Int64 = 0;
  CsfParallelBails: Int64 = 0;

{ いまのスレッドが、並べた計算の働き手か（メインのスレッドも、層を計算している間は真） }
function CsfInParallel: Boolean;

implementation

const
  CsfParChunk = 64;                 // 働き手に配る塊の大きさ

threadvar
  GParActive: Boolean;              // いま、並べた計算の層を評価している
  GParBail: Boolean;                // いまの式は、逐次へ回す

type
  { 働き手のスレッド。Go を待ち、エンジンの ParRun を回し、Done を立てる }
  TCsfParWorker = class(TThread)
  public
    Engine: TCsfEngine;
    Idx: Integer;
    Go, Done: PRTLEvent;
    Quit: Boolean;
    constructor Create(AEngine: TCsfEngine; AIdx: Integer);
    destructor Destroy; override;
    procedure Execute; override;
  end;

procedure ParRun(AEngine: TCsfEngine; AIdx: Integer); forward;

function CsfInParallel: Boolean;
begin
  Result := GParActive;
end;

constructor TCsfParWorker.Create(AEngine: TCsfEngine; AIdx: Integer);
begin
  Engine := AEngine;
  Idx := AIdx;
  Go := RTLEventCreate;
  Done := RTLEventCreate;
  inherited Create(False);
end;

destructor TCsfParWorker.Destroy;
begin
  RTLEventDestroy(Go);
  RTLEventDestroy(Done);
  inherited Destroy;
end;

procedure TCsfParWorker.Execute;
begin
  while True do
  begin
    RTLEventWaitFor(Go);
    if Quit then Exit;
    try
      ParRun(Engine, Idx);
    except
      { ParRun は、式ごとの例外を受け止める。ここに来るのは、思わぬ例外だけ（その塊の式は、逐次へ回る） }
    end;
    RTLEventSetEvent(Done);
  end;
end;

function SameValue(const A, B: TCsfValue): Boolean;
begin
  Result := A.Kind = B.Kind;
  if not Result then Exit;
  case A.Kind of
    vkNumber: Result := A.Num = B.Num;
    vkText: Result := A.Text = B.Text;
    vkBool: Result := A.Bool = B.Bool;
    vkError: Result := A.Err = B.Err;
  end;
end;

{ ---------- 作る・壊す ---------- }

constructor TCsfEngine.Create(AHost: TCsfHost);
begin
  inherited Create;
  FHost := AHost;
  FEv := TCsfEvaluator.Create(AHost);
  CsfRegisterPhase1(FEv.Registry);
  CsfRegisterPhase2(FEv.Registry);
  CsfRegisterPhase3(FEv.Registry);
  CsfRegisterPhase4(FEv.Registry);
  CsfRegisterPhase5(FEv.Registry);
  CsfRegisterPhase6(FEv.Registry);
  CsfRegisterPhase7(FEv.Registry);
  CsfRegisterPhase8(FEv.Registry);
  CsfRegisterPhase9(FEv.Registry);
  CsfRegisterPhase10(FEv.Registry);
  CsfRegisterPhase11(FEv.Registry);
  CsfRegisterPhase12(FEv.Registry);
  CsfRegisterPhase13(FEv.Registry);
  CsfRegisterPhase14(FEv.Registry);
  FEv.DynamicArrays := True;
  FEv.OnSpillRange := @EvalSpillRange;
  FHost.OnEnsure := @EnsureRange;
  FHost.OnNameRef := @NameRefFn;
  FEv.OnName := @EvalName;
  FEv.OnFormulaText := @FormulaText;
  FNames := Classes.TList.Create;
  FNameMap := specialize TDictionary<string, TCsfName>.Create;
  FSpillOwner := specialize TDictionary<Int64, TCsfFormulaCell>.Create;
  FHints := specialize TDictionary<Int64, TCsfHint>.Create;
  FRedo := Classes.TList.Create;
  FPool := TCsfCompilePool.Create;
  FCells := specialize TDictionary<Int64, TCsfFormulaCell>.Create;
  FOwned := Classes.TList.Create;
  FIndex := TCsfDepIndex.Create;
  FPending := Classes.TList.Create;
  FColLists := specialize TDictionary<Int64, Classes.TList>.Create;
  FQueue := Classes.TList.Create;
  FTmp := Classes.TList.Create;
  FVolList := Classes.TList.Create;
  FHostList := Classes.TList.Create;
  FUnresList := Classes.TList.Create;
  SetLength(FStackCell, 64);
  SetLength(FStackState, 64);
end;

destructor TCsfEngine.Destroy;
var
  I: Integer;
  L: Classes.TList;
begin
  for I := 0 to FOwned.Count - 1 do TObject(FOwned[I]).Free;
  FHost.OnEnsure := nil;
  FHost.OnNameRef := nil;
  for I := 0 to FNames.Count - 1 do TObject(FNames[I]).Free;
  FNames.Free;
  FNameMap.Free;
  FUnresList.Free;
  FSpillOwner.Free;
  FHints.Free;
  FRedo.Free;
  FVolList.Free;
  FHostList.Free;
  FTmp.Free;
  FQueue.Free;
  FPending.Free;
  for L in FColLists.Values do L.Free;
  FColLists.Free;
  FIndex.Free;
  FOwned.Free;
  FCells.Free;
  FPool.Free;
  ParFree;
  FEv.Free;
  inherited Destroy;
end;

function TCsfEngine.GetRegistry: TCsfFuncRegistry;
begin
  Result := FEv.Registry;
end;

function TCsfEngine.GetDynamic: Boolean;
begin
  Result := FEv.DynamicArrays;
end;

procedure TCsfEngine.SetDynamic(AValue: Boolean);
begin
  if FEv.DynamicArrays = AValue then Exit;
  FEv.DynamicArrays := AValue;
  if FOwned.Count > 0 then CalculateFull;
end;

procedure TCsfEngine.SetMode(AValue: TCsfCalcMode);
begin
  if FMode = AValue then Exit;
  FMode := AValue;
  if FMode = cmAuto then AfterChange;
end;

function TCsfEngine.CellFor(ASheet, ACol, ARow: Integer): TCsfFormulaCell;
var
  K, ColKey: Int64;
  L: Classes.TList;
begin
  K := CsfDepKey(ASheet, ACol, ARow);
  if not FCells.TryGetValue(K, Result) then
  begin
    Result := TCsfFormulaCell.Create;
    Result.Sheet := ASheet;
    Result.Col := ACol;
    Result.Row := ARow;
    FCells.Add(K, Result);
    FOwned.Add(Result);
    ColKey := Int64(ASheet) * CsfMaxCols + ACol;
    if not FColLists.TryGetValue(ColKey, L) then
    begin
      L := Classes.TList.Create;
      FColLists.Add(ColKey, L);
    end;
    L.Add(Result);
  end;
end;

{ ---------- 依存の組み立て ---------- }

procedure TCsfEngine.Analyze(C: TCsfFormulaCell);
var
  NS, NR: Integer;
begin
  Inc(C.Gen);                        // 古い項目を、無効にする
  C.HasTrig := False;
  C.Volatile := False;
  C.UsesHost := False;
  C.Unres := 0;
  C.HasSpillRef := False;
  NS := 0;
  NR := 0;
  SetLength(C.Singles, Length(C.Comp.Code));
  SetLength(C.Rects, Length(C.Comp.Code));
  SetLength(C.Names, 0);
  AnalyzeCode(C, C.Comp, 0, NS, NR);
  SetLength(C.Singles, NS);
  SetLength(C.Rects, NR);
  if C.Volatile and not C.InVolList then
  begin
    C.InVolList := True;
    FVolList.Add(C);
  end;
  if C.UsesHost and not C.InHostList then
  begin
    C.InHostList := True;
    FHostList.Add(C);
  end;
  if (C.Unres > 0) and not C.InUnresList then
  begin
    C.InUnresList := True;
    FUnresList.Add(C);
  end;
end;

{ 実行の列の参照・関数・名前を、C の依存に足す。名前は、その定義の中も、たどる（深さ 32 まで） }
procedure TCsfEngine.AnalyzeCode(C: TCsfFormulaCell; AComp: TCsfCompiled; ADepth: Integer; var NS, NR: Integer);
var
  I, J, Sh, Cn, Rw, C1, R1, C2, R2: Integer;
  N: TCsfNode;
  Def: TCsfFuncDef;
  Rc: TCsfRect;
  Nm: TCsfName;
  Has: Boolean;
begin
  for I := 0 to High(AComp.Code) do
    case AComp.Code[I].Op of
      opRef, opSpill:
        begin
          if AComp.Code[I].Op = opSpill then C.HasSpillRef := True;
          N := AComp.Code[I].Node;
          if N.HasSheet then Sh := FHost.SheetIndexOf(N.Sheet) else Sh := C.Sheet;
          if Sh < 0 then Inc(C.Unres)
          else
          begin
            Cn := N.C1;
            Rw := N.R1;
            if not N.AC1 then Inc(Cn, C.Col);
            if not N.AR1 then Inc(Rw, C.Row);
            if (Cn >= 0) and (Cn < CsfMaxCols) and (Rw >= 0) and (Rw < CsfMaxRows) then
            begin
              if NS >= Length(C.Singles) then SetLength(C.Singles, NS * 2 + 4);
              C.Singles[NS] := CsfDepKey(Sh, Cn, Rw);
              Inc(NS);
              FIndex.AddSingle(CsfDepKey(Sh, Cn, Rw), C);
            end;
          end;
        end;
      opRng:
        begin
          N := AComp.Code[I].Node;
          if N.HasSheet then Sh := FHost.SheetIndexOf(N.Sheet) else Sh := C.Sheet;
          if Sh < 0 then Inc(C.Unres)
          else
          begin
            case N.Kind of
              nkCols:
                begin
                  C1 := N.C1; C2 := N.C2;
                  if not N.AC1 then Inc(C1, C.Col);
                  if not N.AC2 then Inc(C2, C.Col);
                  R1 := 0; R2 := CsfMaxRows - 1;
                end;
              nkRows:
                begin
                  R1 := N.R1; R2 := N.R2;
                  if not N.AR1 then Inc(R1, C.Row);
                  if not N.AR2 then Inc(R2, C.Row);
                  C1 := 0; C2 := CsfMaxCols - 1;
                end;
            else
              begin
                C1 := N.C1; R1 := N.R1; C2 := N.C2; R2 := N.R2;
                if not N.AC1 then Inc(C1, C.Col);
                if not N.AR1 then Inc(R1, C.Row);
                if not N.AC2 then Inc(C2, C.Col);
                if not N.AR2 then Inc(R2, C.Row);
              end;
            end;
            if (C1 >= 0) and (R1 >= 0) and (C2 < CsfMaxCols) and (R2 < CsfMaxRows) and (C1 <= C2) and (R1 <= R2) then
            begin
              Rc.Sheet := Sh; Rc.C1 := C1; Rc.R1 := R1; Rc.C2 := C2; Rc.R2 := R2;
              if NR >= Length(C.Rects) then SetLength(C.Rects, NR * 2 + 4);
              C.Rects[NR] := Rc;
              Inc(NR);
              FIndex.AddRange(Sh, C1, R1, C2, R2, C);
            end;
          end;
        end;
      opName:
        begin
          Has := False;
          for J := 0 to High(C.Names) do
            if C.Names[J] = AComp.Code[I].Text then begin Has := True; Break; end;
          if not Has then
          begin
            SetLength(C.Names, Length(C.Names) + 1);
            C.Names[High(C.Names)] := AComp.Code[I].Text;
          end;
          Nm := FindName(AComp.Code[I].Text, C.Sheet);
          if (Nm = nil) or (Nm.Comp = nil) then Inc(C.Unres)
          else if not Has and (ADepth < 32) then AnalyzeCode(C, Nm.Comp, ADepth + 1, NS, NR);
        end;
      opCall:
        begin
          Def := FEv.Registry.Find(AComp.Code[I].Text);
          if Def = nil then
          begin
            { 組み込みでない関数：名前の定義の LAMBDA の呼び出し（E18）。名前を使う式として記録する }
            Has := False;
            for J := 0 to High(C.Names) do
              if C.Names[J] = AComp.Code[I].Text then begin Has := True; Break; end;
            if not Has then
            begin
              SetLength(C.Names, Length(C.Names) + 1);
              C.Names[High(C.Names)] := AComp.Code[I].Text;
            end;
            Nm := FindName(AComp.Code[I].Text, C.Sheet);
            if (Nm = nil) or (Nm.Comp = nil) then Inc(C.Unres)
            else if not Has and (ADepth < 32) then AnalyzeCode(C, Nm.Comp, ADepth + 1, NS, NR);
          end
          else
          begin
            if ffVolatile in Def.Flags then C.Volatile := True;
            if ffNeedsHost in Def.Flags then C.UsesHost := True;
          end;
        end;
    end;
end;

{ ---------- ダーティの印 ---------- }

procedure TCsfEngine.Touch(C: TCsfFormulaCell; ANeed: Boolean);
begin
  if FKeepOn and (C.KeepGen = FKeepGen) then Exit;     // A2：構造の編集で、値が変わらない式
  if ANeed then C.Need := True;
  if not C.Pending then
  begin
    C.Pending := True;
    FPending.Add(C);
    FQueue.Add(C);
  end;
end;

procedure TCsfEngine.MarkDependents(ASheet, ACol, ARow: Integer; ANeed: Boolean);
var
  I: Integer;
begin
  FTmp.Clear;
  FIndex.Collect(ASheet, ACol, ARow, FTmp);
  for I := 0 to FTmp.Count - 1 do
  begin
    Touch(TCsfFormulaCell(FTmp[I]), ANeed);
    if FInCalc and (TCsfFormulaCell(FTmp[I]).DoneRound = FRound) and
       (FRippling or TCsfFormulaCell(FTmp[I]).HasTrig) then
      QueueRedo(TCsfFormulaCell(FTmp[I]));
  end;
  FTmp.Clear;
end;

{ こぼれ出しで変わったセルの、依存先に印を付ける（AExcept のアンカーは、除く）。計算済みの式は、やり直す }
procedure TCsfEngine.MarkSpillDeps(ASheet, ACol, ARow: Integer; AExcept: TCsfFormulaCell);
var
  I: Integer;
  P: TCsfFormulaCell;
begin
  CsfLookupTouch(FHost, ASheet, ACol, ARow);
  FTmp.Clear;
  FIndex.Collect(ASheet, ACol, ARow, FTmp);
  for I := 0 to FTmp.Count - 1 do
  begin
    P := TCsfFormulaCell(FTmp[I]);
    if P = AExcept then Continue;
    Touch(P, True);
    if FInCalc and (P.DoneRound = FRound) then QueueRedo(P);
  end;
  FTmp.Clear;
end;

procedure TCsfEngine.QueueRedo(P: TCsfFormulaCell);
begin
  FRippling := True;
  if P.InRedo then Exit;
  P.InRedo := True;
  FRedo.Add(P);
end;

{ 新しくダーティになった式の、依存先を、順にダーティにする（印だけ） }
procedure TCsfEngine.DrainQueue;
var
  I: Integer;
  C: TCsfFormulaCell;
begin
  I := 0;
  while I < FQueue.Count do
  begin
    C := TCsfFormulaCell(FQueue[I]);
    MarkDependents(C.Sheet, C.Col, C.Row, False);
    Inc(I);
  end;
  FQueue.Clear;
end;

{ ---------- 順序を決めて、計算する ---------- }

procedure TCsfEngine.PushCell(C: TCsfFormulaCell);
begin
  if FSp >= Length(FStackCell) then
  begin
    SetLength(FStackCell, FSp * 2);
    SetLength(FStackState, FSp * 2);
  end;
  FStackCell[FSp] := C;
  FStackState[FSp] := 0;
  Inc(FSp);
end;

{ P は、いま訪問中（循環）：スタックの、P から上の、訪問中のセルを、循環とする }
procedure TCsfEngine.MarkCycle(P: TCsfFormulaCell);
var
  K, Lo: Integer;
begin
  { P がスタックにあれば、そこから上。なければ（P は、いま評価中：INDIRECT・OFFSET の再入）、いまの入れ子の底から上 }
  Lo := FBase;
  for K := FSp - 1 downto 0 do
    if (FStackState[K] = 1) and (FStackCell[K] = P) then
    begin
      Lo := K;
      Break;
    end;
  for K := FSp - 1 downto Lo do
    if FStackState[K] = 1 then FStackCell[K].Circ := True;
  FHost.CircularFound(P.Sheet, P.Col, P.Row);
end;

procedure TCsfEngine.Consider(P: TCsfFormulaCell);
begin
  if P.Dead or not P.Pending or (P.DoneRound = FRound) then Exit;
  if FCollect then
  begin
    { 層を決めるとき：層の決まった式は、いちばん深い層だけを覚える。まだのものは、集める }
    if P.ParGen = FParGen then
    begin
      if P.ParLevel < 0 then FParMax := -2
      else if (FParMax >= -1) and (P.ParLevel > FParMax) then FParMax := P.ParLevel;
      Exit;
    end;
    if FParEdgeN >= Length(FParEdges) then SetLength(FParEdges, FParEdgeN * 2 + 64);
    FParEdges[FParEdgeN] := P;
    Inc(FParEdgeN);
    Exit;
  end;
  if P.Visiting then MarkCycle(P) else PushCell(P);
end;

{ 範囲の列の式のセルが、待っているセルの数より少ないとき、それだけを見る。見たら True }
function TCsfEngine.ScanColumns(const R: TCsfRect): Boolean;
var
  Cn, I, J: Integer;
  L: Classes.TList;
  P: TCsfFormulaCell;
  Cost: Int64;
begin
  Result := False;
  if R.C2 - R.C1 >= 32 then Exit;
  Cost := 0;
  for Cn := R.C1 to R.C2 do
    if FColLists.TryGetValue(Int64(R.Sheet) * CsfMaxCols + Cn, L) then Inc(Cost, L.Count);
  if Cost >= FPending.Count then Exit;
  for Cn := R.C1 to R.C2 do
    if FColLists.TryGetValue(Int64(R.Sheet) * CsfMaxCols + Cn, L) then
    begin
      J := 0;
      for I := 0 to L.Count - 1 do
      begin
        P := TCsfFormulaCell(L[I]);
        if P.Dead then Continue;
        L[J] := P;
        Inc(J);
        if (P.Row >= R.R1) and (P.Row <= R.R2) then Consider(P);
      end;
      L.Count := J;
    end;
  Result := True;
end;

procedure TCsfEngine.PushRect(const R: TCsfRect);
var
  Cn, Rw: Integer;
  P: TCsfFormulaCell;
  Area: Int64;
begin
  Area := Int64(R.C2 - R.C1 + 1) * (R.R2 - R.R1 + 1);
  if Area <= 64 then
  begin
    for Rw := R.R1 to R.R2 do
      for Cn := R.C1 to R.C2 do
      begin
        if FCells.TryGetValue(CsfDepKey(R.Sheet, Cn, Rw), P) then Consider(P);
        if (FSpillOwner.Count > 0) and FSpillOwner.TryGetValue(CsfDepKey(R.Sheet, Cn, Rw), P) then Consider(P);
      end;
  end
  else if ScanColumns(R) then
    { 範囲の列にある式のセルだけを見た }
  else
    for Cn := 0 to FPending.Count - 1 do
    begin
      P := TCsfFormulaCell(FPending[Cn]);
      if (P.Sheet = R.Sheet) and (P.Col >= R.C1) and (P.Col <= R.C2) and (P.Row >= R.R1) and (P.Row <= R.R2) then
        Consider(P);
    end;
end;

procedure TCsfEngine.PushPrecedents(X: TCsfFormulaCell);
var
  I: Integer;
  P: TCsfFormulaCell;
begin
  for I := 0 to High(X.Singles) do
    if FCells.TryGetValue(X.Singles[I], P) then Consider(P);
  for I := 0 to High(X.Rects) do PushRect(X.Rects[I]);
end;

function TCsfEngine.StoreResult(X: TCsfFormulaCell; const V: TCsfValue): Boolean;
begin
  Result := not SameValue(FHost.GetValue(X.Sheet, X.Col, X.Row), V);
  if Result then
  begin
    CsfLookupTouch(FHost, X.Sheet, X.Col, X.Row);
    FHost.SetResult(X.Sheet, X.Col, X.Row, V);
    FChangedAny := True;
  end;
end;

{ ---------- こぼれ出し ---------- }

function TCsfEngine.EvalSpillRange(ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
var
  X: TCsfFormulaCell;
begin
  Result := False;
  if not FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), X) then Exit;
  if X.Dead or (X.SpillRows * X.SpillCols <= 1) then Exit;
  ARef.Sheet := ASheet;
  ARef.C1 := X.Col;
  ARef.R1 := X.Row;
  ARef.C2 := X.Col + X.SpillCols - 1;
  ARef.R2 := X.Row + X.SpillRows - 1;
  Result := True;
end;

function TCsfEngine.SpillRange(ASheet, ACol, ARow: Integer; out ARect: TCsfRect): Boolean;
var
  R: TCsfRef;
begin
  Result := EvalSpillRange(ASheet, ACol, ARow, R);
  if Result then
  begin
    ARect.Sheet := R.Sheet; ARect.C1 := R.C1; ARect.R1 := R.R1; ARect.C2 := R.C2; ARect.R2 := R.R2;
  end;
end;

function TCsfEngine.SpillAnchorOf(ASheet, ACol, ARow: Integer; out AAnchorCol, AAnchorRow: Integer): Boolean;
var
  X: TCsfFormulaCell;
begin
  Result := FSpillOwner.TryGetValue(CsfDepKey(ASheet, ACol, ARow), X) and not X.Dead;
  if Result then
  begin
    AAnchorCol := X.Col;
    AAnchorRow := X.Row;
  end;
end;

function TCsfEngine.FixedSize(ASheet, ACol, ARow: Integer; out ARows, ACols: Integer): Boolean;
var
  X: TCsfFormulaCell;
begin
  ARows := 0;
  ACols := 0;
  Result := FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), X) and (X.FixedRows > 0);
  if Result then
  begin
    ARows := X.FixedRows;
    ACols := X.FixedCols;
  end;
end;

function TCsfEngine.IsFixedArray(ASheet, ACol, ARow: Integer): Boolean;
var
  X: TCsfFormulaCell;
begin
  Result := FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), X) and (X.FixedRows > 0);
end;

procedure TCsfEngine.AdoptSpill(ASheet, ACol, ARow, ARows, ACols: Integer; AFixed: Boolean; ARegister: Boolean);
var
  X: TCsfFormulaCell;
  R, C: Integer;
begin
  if not FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), X) then Exit;
  if AFixed then
  begin
    X.FixedRows := ARows;
    X.FixedCols := ACols;
  end;
  if (ARows * ACols <= 1) or not ARegister then Exit;
  X.SpillRows := ARows;
  X.SpillCols := ACols;
  X.PrevArr := nil;
  for R := 0 to ARows - 1 do
    for C := 0 to ACols - 1 do
      if (R <> 0) or (C <> 0) then FSpillOwner.AddOrSetValue(CsfDepKey(ASheet, ACol + C, ARow + R), X);
  SetTrigger(X, ACols, ARows);
end;

{ 広げようとした範囲（アンカーを除く）に、トリガー専用の依存を付ける }
procedure TCsfEngine.SetTrigger(X: TCsfFormulaCell; ACols, ARows: Integer);
var
  Rc: TCsfRect;
  C2, R2: Integer;
begin
  C2 := X.Col + ACols - 1;
  R2 := X.Row + ARows - 1;
  if C2 >= CsfMaxCols then C2 := CsfMaxCols - 1;
  if R2 >= CsfMaxRows then R2 := CsfMaxRows - 1;
  Rc.Sheet := X.Sheet; Rc.C1 := X.Col; Rc.R1 := X.Row; Rc.C2 := C2; Rc.R2 := R2;
  if X.HasTrig and (X.Trig.C2 >= C2) and (X.Trig.R2 >= R2) then Exit;     // 前の範囲が、いまの範囲を含む
  X.Trig := Rc;
  X.HasTrig := True;
  if C2 > X.Col then FIndex.AddRange(X.Sheet, X.Col + 1, X.Row, C2, X.Row, X);
  if R2 > X.Row then FIndex.AddRange(X.Sheet, X.Col, X.Row + 1, C2, R2, X);
end;

procedure TCsfEngine.ReleaseSpill(X: TCsfFormulaCell);
var
  R, C: Integer;
begin
  if X.SpillRows * X.SpillCols > 1 then
  begin
    for R := 0 to X.SpillRows - 1 do
      for C := 0 to X.SpillCols - 1 do
        if (R <> 0) or (C <> 0) then
        begin
          FHost.SpillRelease(X.Sheet, X.Col + C, X.Row + R, X.Col, X.Row);
          FSpillOwner.Remove(CsfDepKey(X.Sheet, X.Col + C, X.Row + R));
          MarkSpillDeps(X.Sheet, X.Col + C, X.Row + R, X);
        end;
    FChangedAny := True;
    MarkSpillDeps(X.Sheet, X.Col, X.Row, nil);       // A1# を読む式
  end;
  X.SpillRows := 0;
  X.SpillCols := 0;
  X.PrevArr := nil;
end;

function SameElem(A, B: TCsfArr; I: Integer): Boolean;
begin
  Result := (A.Kinds[I] = B.Kinds[I]);
  if not Result then Exit;
  case A.Kinds[I] of
    vkNumber, vkBool, vkError: Result := A.Nums[I] = B.Nums[I];
    vkText: Result := A.Texts[I] = B.Texts[I];
  end;
end;

{ 配列の結果を、アンカーとその子に書く。アンカーの値が変わったら True }
function TCsfEngine.ApplySpill(X: TCsfFormulaCell; const AArr: ICsfArr): Boolean;
var
  A, P: TCsfArr;
  Rows, Cols, R, C, I, OldR, OldC: Integer;
  Blocked, SameDims, Structure: Boolean;
  Ad: ICsfArr;
begin
  A := AArr.Get;
  Rows := A.Rows;
  Cols := A.Cols;
  { 固定の大きさ：足りない所は #N/A・超える所は切る }
  Ad := AArr;
  if X.FixedRows > 0 then
  begin
    if (Rows <> X.FixedRows) or (Cols <> X.FixedCols) then
    begin
      Ad := CsfArrNew(X.FixedRows, X.FixedCols);
      for R := 0 to X.FixedRows - 1 do
        for C := 0 to X.FixedCols - 1 do
          if (R < Rows) and (C < Cols) then CsfArrSet(Ad, R, C, A.GetV(R * Cols + C))
          else CsfArrSet(Ad, R, C, CsfErrorValue(ecNA));
      A := Ad.Get;
      Rows := A.Rows;
      Cols := A.Cols;
    end;
  end;
  if Rows * Cols <= 1 then
  begin
    if X.SpillRows > 0 then ReleaseSpill(X);
    Exit(StoreResult(X, A.GetV(0)));
  end;
  SetTrigger(X, Cols, Rows);
  Blocked := (X.Col + Cols > CsfMaxCols) or (X.Row + Rows > CsfMaxRows);
  if not Blocked then
    for R := 0 to Rows - 1 do
    begin
      for C := 0 to Cols - 1 do
        if ((R <> 0) or (C <> 0)) and FHost.SpillBlocked(X.Sheet, X.Col + C, X.Row + R, X.Col, X.Row) then
        begin
          Blocked := True;
          Break;
        end;
      if Blocked then Break;
    end;
  if Blocked then
  begin
    ReleaseSpill(X);
    Exit(StoreResult(X, CsfErrorValue(ecSpill)));
  end;
  P := nil;
  if X.PrevArr <> nil then P := X.PrevArr.Get;
  OldR := X.SpillRows;
  OldC := X.SpillCols;
  SameDims := (P <> nil) and (OldR = Rows) and (OldC = Cols);
  Structure := False;
  { 新しい範囲の外の、古い子を、解放 }
  if OldR * OldC > 1 then
    for R := 0 to OldR - 1 do
      for C := 0 to OldC - 1 do
        if ((R <> 0) or (C <> 0)) and ((R >= Rows) or (C >= Cols)) then
        begin
          FHost.SpillRelease(X.Sheet, X.Col + C, X.Row + R, X.Col, X.Row);
          FSpillOwner.Remove(CsfDepKey(X.Sheet, X.Col + C, X.Row + R));
          MarkSpillDeps(X.Sheet, X.Col + C, X.Row + R, X);
          Structure := True;
        end;
  if (OldR <> Rows) or (OldC <> Cols) then Structure := True;
  I := 0;
  for R := 0 to Rows - 1 do
    for C := 0 to Cols - 1 do
    begin
      if not (SameDims and SameElem(P, A, I)) then
      begin
        if (R <> 0) or (C <> 0) then
        begin
          FHost.SpillSet(X.Sheet, X.Col + C, X.Row + R, A.GetV(I), X.Col, X.Row);
          FSpillOwner.AddOrSetValue(CsfDepKey(X.Sheet, X.Col + C, X.Row + R), X);
          MarkSpillDeps(X.Sheet, X.Col + C, X.Row + R, X);
          FChangedAny := True;
        end;
        Structure := True;
      end;
      Inc(I);
    end;
  X.SpillRows := Rows;
  X.SpillCols := Cols;
  X.PrevArr := Ad;
  Result := StoreResult(X, A.GetV(0));
  if Structure then MarkSpillDeps(X.Sheet, X.Col, X.Row, nil);       // A1# を読む式
end;

function TCsfEngine.ApplyResult(X: TCsfFormulaCell; const AValue: TCsfValue): Boolean;
var
  V: TCsfValue;
  Ad: ICsfArr;
  R, C: Integer;
begin
  V := AValue;
  if FHost.SpillSupported and FEv.DynamicArrays then
  begin
    if V.Kind = vkArray then Exit(ApplySpill(X, V.Arr));
    if X.FixedRows * X.FixedCols > 1 then
    begin
      { 固定の大きさ：1 つの値は、全部のセルに }
      Ad := CsfArrNew(X.FixedRows, X.FixedCols);
      for R := 0 to X.FixedRows - 1 do
        for C := 0 to X.FixedCols - 1 do CsfArrSet(Ad, R, C, V);
      Exit(ApplySpill(X, Ad));
    end;
  end;
  if V.Kind = vkArray then V := CsfArrGet(V.Arr, 0, 0);
  if X.SpillRows > 0 then ReleaseSpill(X);
  Result := StoreResult(X, V);
end;

procedure TCsfEngine.EvaluateCell(X: TCsfFormulaCell);
var
  V: TCsfValue;
begin
  if X.Circ then
    V := CsfNumberValue(0)
  else if X.Need then
  begin
    V := FEv.Eval(X.Comp, X.Sheet, X.Col, X.Row);
    Inc(FEvalCount);
  end
  else
    Exit;
  if ApplyResult(X, V) then
  begin
    MarkDependents(X.Sheet, X.Col, X.Row, True);
    DrainQueue;
  end;
end;

{ スタックの ABase より上を、空になるまで処理する（入れ子のとき、ABase は、外側の高さ） }
procedure TCsfEngine.ResolveLoop(ABase: Integer);
var
  X: TCsfFormulaCell;
begin
  while FSp > ABase do
  begin
    X := FStackCell[FSp - 1];
    if X.DoneRound = FRound then
    begin
      Dec(FSp);
      Continue;
    end;
    if FStackState[FSp - 1] = 0 then
    begin
      if X.Visiting then
      begin
        Dec(FSp);
        Continue;
      end;
      FStackState[FSp - 1] := 1;
      X.Visiting := True;
      X.Circ := False;
      PushPrecedents(X);
    end
    else
    begin
      Dec(FSp);
      EvaluateCell(X);               // 評価の間も、訪問中（INDIRECT・OFFSET の再入で、戻ってきたら、循環）
      X.Visiting := False;
      X.DoneRound := FRound;
    end;
  end;
end;

procedure TCsfEngine.ResolveCell(ARoot: TCsfFormulaCell);
begin
  FSp := 0;
  FBase := 0;
  PushCell(ARoot);
  ResolveLoop(0);
end;

{ INDIRECT・OFFSET が返した範囲の、計算待ちの式を、先に計算する（再入）。深さの上限は 128 }
procedure TCsfEngine.EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer);
var
  Base, SaveBase: Integer;
  R: TCsfRect;
begin
  if GParActive then
  begin
    GParBail := True;        // 並べた計算の中：その式は、逐次へ回す
    Exit;
  end;
  if not FInCalc or (FPending.Count = 0) then Exit;
  if FNest >= 128 then
  begin
    FNeedSecond := True;
    Exit;
  end;
  Base := FSp;
  SaveBase := FBase;
  FBase := Base;
  Inc(FNest);
  try
    R.Sheet := ASheet; R.C1 := ACol1; R.R1 := ARow1; R.C2 := ACol2; R.R2 := ARow2;
    PushRect(R);
    ResolveLoop(Base);
  finally
    Dec(FNest);
    FBase := SaveBase;
    FSp := Base;
  end;
end;

procedure TCsfEngine.Flush;
begin
  if FChangedAny then
  begin
    FChangedAny := False;
    FHost.FormulaChanged;
  end;
end;

{ ---------- マルチコアの 2 段目（設計書 5.4）：層に分けて、独立した式を並べて計算する ---------- }

{ 1 つのスレッドの仕事：塊を取っては、式を評価し、結果を FParRes に書く（エンジンの状態は、読むだけ） }
procedure ParRun(AEngine: TCsfEngine; AIdx: Integer);
var
  E: TCsfEngine;
  Ev: TCsfEvaluator;
  K, I, Lo, Hi: Integer;
  X: TCsfFormulaCell;
begin
  E := AEngine;
  Ev := E.FParEvs[AIdx];
  {$IF defined(CPUX86_64) or defined(CPUI386)}
  if AIdx > 0 then
  begin
    { 浮動小数点の例外の印と丸めを、メインのスレッドと同じにする（結果をビットまで同じにする） }
    SetMXCSR(E.FParMxcsr);
    Set8087CW(Word(E.FParRound));
  end;
  {$ENDIF}
  GParActive := True;
  CsfLookupBegin;
  try
    while True do
    begin
      K := InterLockedIncrement(E.FParNext) - 1;
      Lo := K * CsfParChunk;
      if Lo >= E.FParJobN then Break;
      Hi := Lo + CsfParChunk - 1;
      if Hi >= E.FParJobN then Hi := E.FParJobN - 1;
      for I := Lo to Hi do
      begin
        X := E.FParJobs[I];
        GParBail := False;
        try
          E.FParRes[I] := Ev.Eval(X.Comp, X.Sheet, X.Col, X.Row);
          E.FParBad[I] := GParBail;
        except
          E.FParBad[I] := True;
        end;
      end;
    end;
  finally
    CsfLookupEnd;
    GParActive := False;
    GParBail := False;
  end;
end;

{ 並べられない式：揮発・ホストの状態・未解決・名前・こぼれ（いま・前・固定・トリガー・参照） }
function TCsfEngine.ParSerialOnly(X: TCsfFormulaCell): Boolean;
begin
  Result := X.Volatile or X.UsesHost or (X.Unres > 0) or (Length(X.Names) > 0) or X.HasTrig or
    X.HasSpillRef or (X.FixedRows > 0) or (X.FixedCols > 0) or (X.SpillRows > 0) or (X.PrevArr <> nil) or X.InRedo;
end;

{ ARoot から、前の式をたどって（深さ優先・再帰しない）、層を決める。
  層 = 前の式の、いちばん深い層 + 1（前がなければ 0）。逐次だけの式・循環・それらに依る式は、-2 }
procedure TCsfEngine.ParLevelOf(ARoot: TCsfFormulaCell);
var
  Sp, J, L: Integer;
  X, P: TCsfFormulaCell;

  procedure Push(C: TCsfFormulaCell);
  begin
    if Sp >= Length(FParStk) then
    begin
      SetLength(FParStk, Sp * 2 + 64);
      SetLength(FParStkE, Sp * 2 + 64);
      SetLength(FParStkL, Sp * 2 + 64);
    end;
    FParStk[Sp] := C;
    FParStkE[Sp] := -1;
    Inc(Sp);
  end;

begin
  Sp := 0;
  Push(ARoot);
  while Sp > 0 do
  begin
    X := FParStk[Sp - 1];
    if FParStkE[Sp - 1] < 0 then
    begin
      { はじめて見る：前の式を集め、まだのものを積む }
      if X.ParGen = FParGen then
      begin
        Dec(Sp);
        Continue;
      end;
      X.ParGen := FParGen;
      if ParSerialOnly(X) then
      begin
        X.ParLevel := -2;
        Dec(Sp);
        Continue;
      end;
      X.ParLevel := -1;
      FParStkE[Sp - 1] := FParEdgeN;
      FParMax := -1;
      PushPrecedents(X);
      FParStkL[Sp - 1] := FParMax;
      for J := FParStkE[Sp - 1] to FParEdgeN - 1 do
        if FParEdges[J].ParGen <> FParGen then Push(FParEdges[J]);
    end
    else
    begin
      { 前の式が、みな決まった }
      L := FParStkL[Sp - 1];
      if L <> -2 then
        for J := FParStkE[Sp - 1] to FParEdgeN - 1 do
        begin
          P := FParEdges[J];
          if (P.ParGen <> FParGen) or (P.ParLevel < 0) then
          begin
            L := -2;
            Break;
          end;
          if P.ParLevel > L then L := P.ParLevel;
        end;
      if L = -2 then X.ParLevel := -2 else X.ParLevel := L + 1;
      FParEdgeN := FParStkE[Sp - 1];
      Dec(Sp);
    end;
  end;
end;

{ スレッドごとの評価器と働き手を、AThreads 個まで用意する（関数の表は、借りる） }
procedure TCsfEngine.ParPrepare(AThreads: Integer);
var
  J, Old: Integer;
begin
  Old := Length(FParEvs);
  if Old < AThreads then
  begin
    SetLength(FParEvs, AThreads);
    SetLength(FParThreads, AThreads);
    for J := Old to AThreads - 1 do
    begin
      FParEvs[J] := TCsfEvaluator.CreateShared(FHost, FEv.Registry);
      FParEvs[J].OnName := @ParNameBail;
      FParEvs[J].OnSpillRange := @ParSpillBail;
      FParEvs[J].OnFormulaText := @FormulaText;
      if J > 0 then FParThreads[J] := TCsfParWorker.Create(Self, J) else FParThreads[J] := nil;
    end;
  end;
  for J := 0 to AThreads - 1 do FParEvs[J].DynamicArrays := FEv.DynamicArrays;
end;

procedure TCsfEngine.ParFree;
var
  J: Integer;
  W: TCsfParWorker;
begin
  for J := 1 to High(FParThreads) do
    if FParThreads[J] <> nil then
    begin
      W := TCsfParWorker(FParThreads[J]);
      W.Quit := True;
      RTLEventSetEvent(W.Go);
      W.WaitFor;
      W.Free;
      FParThreads[J] := nil;
    end;
  for J := 0 to High(FParEvs) do FreeAndNil(FParEvs[J]);
  SetLength(FParEvs, 0);
  SetLength(FParThreads, 0);
end;

{ 働き手の評価器の、名前とこぼれの参照：エンジンの状態を使うので、その式は、逐次へ回す（ふつうは、前もって逐次だけに分けてある） }
function TCsfEngine.ParNameBail(const AKey: string; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  GParBail := True;
  Result := CsfErr(ecName);
end;

function TCsfEngine.ParSpillBail(ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
begin
  GParBail := True;
  ARef := Default(TCsfRef);
  Result := False;
end;

{ 計算待ちの式の層を決め、層ごとに、評価する式を、スレッドに塊で配る。結果は、層の終わりに、メインのスレッドが、
  逐次の道と同じ手順（ApplyResult・依存先の印）で書く。逐次へ回す式が出たら、その層を書き終えて、やめる（残りは逐次の道） }
procedure TCsfEngine.ParallelPass;
var
  I, J, K, N, NL, T, Lo, Hi: Integer;
  C, X: TCsfFormulaCell;
  Cnt: array of Integer;
  Order: array of TCsfFormulaCell;
  Stop, Dyn: Boolean;
begin
  Inc(FParGen);
  FParEdgeN := 0;
  FCollect := True;
  try
    for I := 0 to FPending.Count - 1 do
    begin
      C := TCsfFormulaCell(FPending[I]);
      if C.Dead or (C.DoneRound = FRound) or (C.ParGen = FParGen) then Continue;
      ParLevelOf(C);
    end;
  finally
    FCollect := False;
    FParEdgeN := 0;
  end;
  { 層ごとに並べる（数えて並べる。同じ層の中は、計算待ちの順） }
  N := 0;
  NL := 0;
  for I := 0 to FPending.Count - 1 do
  begin
    C := TCsfFormulaCell(FPending[I]);
    if (C.ParGen = FParGen) and (C.ParLevel >= 0) and not C.Dead and (C.DoneRound <> FRound) then
    begin
      Inc(N);
      if C.ParLevel >= NL then NL := C.ParLevel + 1;
    end;
  end;
  if N < CsfParallelMin then Exit;
  SetLength(Cnt, NL + 1);
  for I := 0 to FPending.Count - 1 do
  begin
    C := TCsfFormulaCell(FPending[I]);
    if (C.ParGen = FParGen) and (C.ParLevel >= 0) and not C.Dead and (C.DoneRound <> FRound) then
      Inc(Cnt[C.ParLevel + 1]);
  end;
  for K := 1 to NL do Inc(Cnt[K], Cnt[K - 1]);
  SetLength(Order, N);
  for I := 0 to FPending.Count - 1 do
  begin
    C := TCsfFormulaCell(FPending[I]);
    if (C.ParGen = FParGen) and (C.ParLevel >= 0) and not C.Dead and (C.DoneRound <> FRound) then
    begin
      Order[Cnt[C.ParLevel]] := C;
      Inc(Cnt[C.ParLevel]);
    end;
  end;
  { いま Cnt[K] は、層 K の終わり（= 層 K + 1 の始め） }
  if CsfParallelThreads > 0 then T := CsfParallelThreads else T := TThread.ProcessorCount;
  if T > 16 then T := 16;
  if T < 1 then T := 1;
  ParPrepare(T);
  {$IF defined(CPUX86_64) or defined(CPUI386)}
  FParMxcsr := GetMXCSR;
  FParRound := Get8087CW;
  {$ENDIF}
  Dyn := FHost.SpillSupported and FEv.DynamicArrays;
  Stop := False;
  Lo := 0;
  for K := 0 to NL - 1 do
  begin
    Hi := Cnt[K];
    FParJobN := 0;
    for I := Lo to Hi - 1 do
    begin
      X := Order[I];
      if X.Dead or (X.DoneRound = FRound) then Continue;
      if X.Need then
      begin
        if FParJobN >= Length(FParJobs) then SetLength(FParJobs, FParJobN * 2 + 256);
        FParJobs[FParJobN] := X;
        Inc(FParJobN);
      end
      else
      begin
        { 入力が変わっていない：評価しない（逐次の道の EvaluateCell と同じ） }
        X.Circ := False;
        X.Visiting := False;
        X.DoneRound := FRound;
      end;
    end;
    Lo := Hi;
    if FParJobN = 0 then Continue;
    if Length(FParRes) < FParJobN then
    begin
      SetLength(FParRes, Length(FParJobs));
      SetLength(FParBad, Length(FParJobs));
    end;
    for I := 0 to FParJobN - 1 do FParBad[I] := True;      // 評価できたものだけ、働き手が偽にする
    FParNext := 0;
    FParUse := 1;
    if (FParJobN >= CsfParallelLayerMin) and (T > 1) then
    begin
      FParUse := (FParJobN + CsfParChunk - 1) div CsfParChunk;
      if FParUse > T then FParUse := T;
    end;
    { 働き手が読むときだけ、読むときに作る物を先に作る（主のスレッドだけなら、今までどおり、読むときに作る。
      深い鎖（1 層に 1 式）で、層ごとに全部を作り直さない） }
    if FParUse > 1 then FHost.PrepareRead;
    for J := 1 to FParUse - 1 do RTLEventSetEvent(TCsfParWorker(FParThreads[J]).Go);
    try
      ParRun(Self, 0);
    finally
      for J := 1 to FParUse - 1 do RTLEventWaitFor(TCsfParWorker(FParThreads[J]).Done);
    end;
    { 結果を書く（メインのスレッド・層の中の順） }
    for I := 0 to FParJobN - 1 do
    begin
      X := FParJobs[I];
      FParJobs[I] := nil;
      if FParBad[I] or (Dyn and (FParRes[I].Kind = vkArray)) then
      begin
        { 名前・こぼれの参照・INDIRECT・例外・新しいこぼれ：逐次の道で、もう 1 度計算する }
        Stop := True;
        Inc(CsfParallelBails);
        CsfClearValue(FParRes[I]);
        Continue;
      end;
      Inc(FEvalCount);
      Inc(CsfParallelEvals);
      X.Circ := False;
      if ApplyResult(X, FParRes[I]) then
      begin
        MarkDependents(X.Sheet, X.Col, X.Row, True);
        DrainQueue;
      end;
      X.Visiting := False;
      X.DoneRound := FRound;
      CsfClearValue(FParRes[I]);
    end;
    if Stop then Break;
  end;
end;

procedure TCsfEngine.RunCalc;
var
  I, N, K, Pass, VolPass: Integer;
  Again: Boolean;
  C: TCsfFormulaCell;
begin
  if FInCalc then Exit;
  FInCalc := True;
  CsfLookupBegin;
  try
    Inc(FRound);
    { 揮発する式は、何かの再計算のたびに、計算し直す }
    N := 0;
    for I := 0 to FVolList.Count - 1 do
    begin
      C := TCsfFormulaCell(FVolList[I]);
      if C.Dead or not C.Volatile then
      begin
        C.InVolList := False;
        Continue;
      end;
      FVolList[N] := C;
      Inc(N);
      Touch(C, True);
    end;
    FVolList.Count := N;
    DrainQueue;
    FNeedSecond := False;
    VolPass := 0;
    { マルチコアの 2 段目：独立した式を、層ごとに並べて計算する。残り（逐次だけの式・やり直し）は、下の逐次の道が計算する }
    if CsfParallel and (FPending.Count >= CsfParallelMin) then ParallelPass;
    repeat
    I := 0;
    Pass := 0;
    repeat
      while I < FPending.Count do
      begin
        C := TCsfFormulaCell(FPending[I]);
        if not C.Dead and (C.DoneRound <> FRound) then ResolveCell(C);
        Inc(I);
      end;
      { こぼれ出しで、計算済みの式の入力が変わった：その式を、やり直す }
      if FRedo.Count > 0 then
      begin
        Inc(Pass);
        N := FRedo.Count;
        for K := 0 to N - 1 do
        begin
          C := TCsfFormulaCell(FRedo[K]);
          C.InRedo := False;
          if C.Dead then Continue;
          C.DoneRound := 0;
          C.Need := True;
        end;
        FTmp.Clear;
        for K := 0 to N - 1 do FTmp.Add(FRedo[K]);
        FRedo.Clear;
        for K := 0 to N - 1 do
        begin
          C := TCsfFormulaCell(FTmp[K]);
          if not C.Dead and (C.DoneRound <> FRound) then ResolveCell(C);
        end;
        FTmp.Clear;
      end;
    until ((FRedo.Count = 0) and (I >= FPending.Count)) or (Pass > 30);
    Again := FNeedSecond and (VolPass < 2);
    if Again then
    begin
      { 再入の深さの上限を超えた：揮発の式だけを、もう 1 回、計算する }
      Inc(VolPass);
      FNeedSecond := False;
      Inc(FRound);
      for K := 0 to FRedo.Count - 1 do TCsfFormulaCell(FRedo[K]).InRedo := False;
      FRedo.Clear;
      for K := 0 to FPending.Count - 1 do
      begin
        C := TCsfFormulaCell(FPending[K]);
        C.Need := C.Volatile and not C.Dead;
        C.Circ := False;
        C.Visiting := False;
      end;
    end;
    until not Again;
    FRippling := False;
    for K := 0 to FRedo.Count - 1 do TCsfFormulaCell(FRedo[K]).InRedo := False;
    FRedo.Clear;
    for I := 0 to FPending.Count - 1 do
    begin
      C := TCsfFormulaCell(FPending[I]);
      C.Pending := False;
      C.Need := False;
      C.Circ := False;
      C.Visiting := False;
    end;
    FPending.Clear;
    FQueue.Clear;
  finally
    FInCalc := False;
    CsfLookupEnd;
  end;
  Flush;
end;

{ ホストの状態（行の非表示・印）が変わった：その状態に依存する式（SUBTOTAL・AGGREGATE）を、計算し直す }
procedure TCsfEngine.NotifyHiddenChanged(ASheet: Integer);
var
  I, N: Integer;
  C: TCsfFormulaCell;
begin
  N := 0;
  for I := 0 to FHostList.Count - 1 do
  begin
    C := TCsfFormulaCell(FHostList[I]);
    if C.Dead or not C.UsesHost then
    begin
      C.InHostList := False;
      Continue;
    end;
    FHostList[N] := C;
    Inc(N);
    Touch(C, True);
  end;
  FHostList.Count := N;
  DrainQueue;
  AfterChange;
end;

procedure TCsfEngine.AfterChange;
begin
  if (FMode = cmAuto) and (FUpdateDepth = 0) then RunCalc;
end;

{ 未解決の式：関数の登録・シートの追加で、解決したものを、計算し直す }
procedure TCsfEngine.ReResolve;
var
  I, N, Old: Integer;
  C: TCsfFormulaCell;
begin
  N := 0;
  for I := 0 to FUnresList.Count - 1 do
  begin
    C := TCsfFormulaCell(FUnresList[I]);
    if C.Dead then
    begin
      C.InUnresList := False;
      Continue;
    end;
    Old := C.Unres;
    Analyze(C);
    if C.Unres < Old then Touch(C, True);
    if C.Unres > 0 then
    begin
      FUnresList[N] := C;
      Inc(N);
    end
    else
      C.InUnresList := False;
  end;
  FUnresList.Count := N;
  DrainQueue;
end;

{ ---------- 公開 ---------- }

function TCsfEngine.SelfRef(C: TCsfFormulaCell): Boolean;
var
  I: Integer;
  R: TCsfRect;
begin
  Result := False;
  for I := 0 to High(C.Singles) do
    if C.Singles[I] = CsfDepKey(C.Sheet, C.Col, C.Row) then Exit(True);
  for I := 0 to High(C.Rects) do
  begin
    R := C.Rects[I];
    if (R.Sheet = C.Sheet) and (C.Col >= R.C1) and (C.Col <= R.C2) and (C.Row >= R.R1) and (C.Row <= R.R2) then
      Exit(True);
  end;
end;

function TCsfEngine.SetFormula(ASheet, ACol, ARow: Integer; const AText: string; out AErr: TCsfParseError): Boolean;
begin
  Result := DoSetFormula(ASheet, ACol, ARow, AText, 0, 0, AErr);
end;

function TCsfEngine.SetArrayFormula(ASheet, ACol, ARow: Integer; const AText: string; ARows, ACols: Integer;
  out AErr: TCsfParseError): Boolean;
begin
  Result := DoSetFormula(ASheet, ACol, ARow, AText, ARows, ACols, AErr);
end;

function TCsfEngine.DoSetFormula(ASheet, ACol, ARow: Integer; const AText: string; ARows, ACols: Integer;
  out AErr: TCsfParseError): Boolean;
var
  N: TCsfNode;
  Comp: TCsfCompiled;
  K: Int64;
  H: TCsfHint;
begin
  AErr.Pos := 0;
  AErr.Msg := '';
  if (AText = '') or (AText[1] <> '=') then
  begin
    AErr.Pos := 1;
    AErr.Msg := '式は = で始めます';
    Exit(False);
  end;
  { 写した式（TranslatedSource）：控えた木を使い、解析しない }
  if FHints.Count > 0 then
  begin
    K := CsfDepKey(ASheet, ACol, ARow);
    if FHints.TryGetValue(K, H) then
    begin
      FHints.Remove(K);
      if H.Text = AText then
      begin
        PlaceFormula(ASheet, ACol, ARow, H.Comp, AText, ARows, ACols);
        Exit(True);
      end;
    end;
  end;
  if not CsfParse(AText, N, AErr) then Exit(False);
  try
    Comp := FPool.Compile(N, ACol, ARow);
  finally
    N.Free;
  end;
  PlaceFormula(ASheet, ACol, ARow, Comp, AText, ARows, ACols);
  Result := True;
end;

procedure TCsfEngine.PlaceFormula(ASheet, ACol, ARow: Integer; AComp: TCsfCompiled; const AText: string; ARows, ACols: Integer);
var
  C, Owner: TCsfFormulaCell;
  V: TCsfValue;
begin
  { こぼれ出しの子の位置に、式を置いた：その子は、子でなくなる。アンカーは、作り直す }
  if (FSpillOwner.Count > 0) and FSpillOwner.TryGetValue(CsfDepKey(ASheet, ACol, ARow), Owner) then
  begin
    FSpillOwner.Remove(CsfDepKey(ASheet, ACol, ARow));
    Owner.PrevArr := nil;
    CsfLookupTouch(FHost, ASheet, ACol, ARow);
    FHost.SpillRelease(ASheet, ACol, ARow, Owner.Col, Owner.Row);
    Touch(Owner, True);
  end;
  C := CellFor(ASheet, ACol, ARow);
  C.Comp := AComp;
  C.Source := AText;
  C.FixedRows := ARows;
  C.FixedCols := ACols;
  if FPlaceKeep then C.KeepGen := FKeepGen;     // A2：値が変わらない（結果は、ホストが一緒に動かした）
  Analyze(C);
  { 式が変わった：結果が前と同じでも、依存先は、前の値を見ていたかもしれないので、計算し直す }
  MarkDependents(ASheet, ACol, ARow, True);
  if FMode = cmManual then
  begin
    { 手動：入れたセルだけ、いまの値で計算する。依存先は、ダーティにするだけ }
    if SelfRef(C) then
    begin
      V := CsfNumberValue(0);
      FHost.CircularFound(ASheet, ACol, ARow);
    end
    else
    begin
      V := FEv.Eval(AComp, ASheet, ACol, ARow);
      Inc(FEvalCount);
    end;
    if ApplyResult(C, V) then
    begin
      MarkDependents(ASheet, ACol, ARow, True);
      DrainQueue;
    end;
    Flush;
  end
  else
  begin
    Touch(C, True);
    DrainQueue;
    AfterChange;
  end;
end;

function TCsfEngine.SetFormulaCached(ASheet, ACol, ARow: Integer; const AText: string;
  const ACached: TCsfValue): Boolean;
var
  N: TCsfNode;
  Er: TCsfParseError;
  Comp: TCsfCompiled;
  C: TCsfFormulaCell;
begin
  Result := False;
  if (AText = '') or (AText[1] <> '=') then Exit;
  if not CsfParse(AText, N, Er) then Exit;
  try
    Comp := FPool.Compile(N, ACol, ARow);
  finally
    N.Free;
  end;
  C := CellFor(ASheet, ACol, ARow);
  C.Comp := Comp;
  C.Source := AText;
  Analyze(C);
  if ACached.Kind = vkEmpty then
    Touch(C, True)            // 結果がない式：計算していない。次の計算で、評価する
  else
  begin
    CsfLookupTouch(FHost, ASheet, ACol, ARow);
    FHost.SetResult(ASheet, ACol, ARow, ACached);
  end;
  Result := True;
end;

procedure TCsfEngine.ClearFormula(ASheet, ACol, ARow: Integer);
var
  C: TCsfFormulaCell;
  K: Int64;
begin
  K := CsfDepKey(ASheet, ACol, ARow);
  if not FCells.TryGetValue(K, C) then Exit;
  ReleaseSpill(C);
  C.Dead := True;
  Inc(C.Gen);
  FCells.Remove(K);
  MarkDependents(ASheet, ACol, ARow, True);
  DrainQueue;
  AfterChange;
end;

function TCsfEngine.HasFormula(ASheet, ACol, ARow: Integer): Boolean;
begin
  Result := FCells.ContainsKey(CsfDepKey(ASheet, ACol, ARow));
end;

function TCsfEngine.FormulaText(ASheet, ACol, ARow: Integer): string;
var
  C: TCsfFormulaCell;
begin
  if FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), C) then
    Result := CsfUnparse(C.Comp, ACol, ARow)
  else
    Result := '';
end;

procedure TCsfEngine.NotifyChanged(ASheet, ACol, ARow: Integer);
var
  X: TCsfFormulaCell;
  K: Int64;
begin
  CsfLookupTouch(FHost, ASheet, ACol, ARow);    // 計算の途中の書き込みでも、使い回しの索引・集計を捨てる
  { 子のセルが、利用者の書き込みで、変わった：子でなくなる。アンカーは、作り直す }
  K := CsfDepKey(ASheet, ACol, ARow);
  if (FSpillOwner.Count > 0) and FSpillOwner.TryGetValue(K, X) then
  begin
    FSpillOwner.Remove(K);
    X.PrevArr := nil;
    Touch(X, True);
  end;
  MarkDependents(ASheet, ACol, ARow, True);
  DrainQueue;
  AfterChange;
end;

procedure TCsfEngine.NotifyRectChanged(ASheet, AC1, AR1, AC2, AR2: Integer);
var
  I: Integer;
begin
  CsfLookupClear;                     // 使い回しの索引・集計を、全部捨てる
  FTmp.Clear;
  FIndex.CollectRect(ASheet, AC1, AR1, AC2, AR2, FTmp);
  for I := 0 to FTmp.Count - 1 do
  begin
    Touch(TCsfFormulaCell(FTmp[I]), True);
    if FInCalc and (TCsfFormulaCell(FTmp[I]).DoneRound = FRound) and
       (FRippling or TCsfFormulaCell(FTmp[I]).HasTrig) then
      QueueRedo(TCsfFormulaCell(FTmp[I]));
  end;
  FTmp.Clear;
  DrainQueue;
  AfterChange;
end;

procedure TCsfEngine.EndKeep;
begin
  FKeepOn := False;
end;

procedure TCsfEngine.BeginUpdate;
begin
  Inc(FUpdateDepth);
end;

procedure TCsfEngine.EndUpdate;
begin
  if FUpdateDepth = 0 then Exit;
  Dec(FUpdateDepth);
  if FUpdateDepth = 0 then
  begin
    FKeepOn := False;
    AfterChange;
  end;
end;

procedure TCsfEngine.Calculate;
begin
  ReResolve;
  RunCalc;
end;

procedure TCsfEngine.CalculateFull;
var
  I: Integer;
  C: TCsfFormulaCell;
begin
  ReResolve;
  { すべての子を、空にしてから、式を置いた順に、計算する }
  for I := 0 to FOwned.Count - 1 do
  begin
    C := TCsfFormulaCell(FOwned[I]);
    if not C.Dead and (C.SpillRows * C.SpillCols > 1) then ReleaseSpill(C);
  end;
  for I := 0 to FOwned.Count - 1 do
  begin
    C := TCsfFormulaCell(FOwned[I]);
    if not C.Dead then Touch(C, True);
  end;
  DrainQueue;
  RunCalc;
end;

procedure TCsfEngine.RefreshFormula(ASheet, ACol, ARow: Integer);
var
  C: TCsfFormulaCell;
begin
  if not FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), C) then Exit;
  Touch(C, True);
  MarkDependents(ASheet, ACol, ARow, True);
  DrainQueue;
  AfterChange;
end;

procedure TCsfEngine.ClearSheet(ASheet: Integer);
var
  I, J: Integer;
  C: TCsfFormulaCell;
  Hit: Boolean;
begin
  for I := 0 to FOwned.Count - 1 do
  begin
    C := TCsfFormulaCell(FOwned[I]);
    if C.Dead or (C.Sheet <> ASheet) then Continue;
    ReleaseSpill(C);
    C.Dead := True;
    Inc(C.Gen);
    FCells.Remove(CsfDepKey(C.Sheet, C.Col, C.Row));
    MarkDependents(C.Sheet, C.Col, C.Row, True);
  end;
  { そのシートのセルを参照する式は、読み直す（シートがなくなった・読み込み直した） }
  for I := 0 to FOwned.Count - 1 do
  begin
    C := TCsfFormulaCell(FOwned[I]);
    if C.Dead then Continue;
    Hit := False;
    for J := 0 to High(C.Singles) do
      if Integer(C.Singles[J] shr 45) = ASheet then begin Hit := True; Break; end;
    if not Hit then
      for J := 0 to High(C.Rects) do
        if C.Rects[J].Sheet = ASheet then begin Hit := True; Break; end;
    if Hit then Touch(C, True);
  end;
  DrainQueue;
  AfterChange;
end;

function TCsfEngine.CheckText(const AText: string; out AErr: TCsfParseError): Boolean;
var
  N: TCsfNode;

  function Walk(X: TCsfNode): Boolean;
  var
    I, K: Integer;
    Ok1: Boolean;
    Def: TCsfFuncDef;
  begin
    Result := True;
    if (X.Kind = nkCall) and (X.Text = 'LET') then
    begin
      Ok1 := (Length(X.Kids) >= 3) and Odd(Length(X.Kids));
      if Ok1 then
        for I := 0 to (Length(X.Kids) - 3) div 2 do
          if (X.Kids[2 * I].Kind <> nkName) or (X.Kids[2 * I].Text = 'R') or (X.Kids[2 * I].Text = 'C') then Ok1 := False;
      if not Ok1 then
      begin
        AErr.Pos := Pos('LET(', CsfAsciiUpper(AText));
        if AErr.Pos = 0 then AErr.Pos := 1;
        AErr.Msg := 'LET: 名前と値の組、最後の計算の形が正しくありません';
        Exit(False);
      end;
    end;
    if (X.Kind = nkCall) and (X.Text = 'LAMBDA') then
    begin
      Ok1 := (Length(X.Kids) >= 1) and (Length(X.Kids) <= 254);
      if Ok1 then
        for I := 0 to High(X.Kids) - 1 do
        begin
          if X.Kids[I].Kind <> nkName then Ok1 := False
          else
            for K := 0 to I - 1 do
              if X.Kids[K].Text = X.Kids[I].Text then Ok1 := False;
        end;
      if not Ok1 then
      begin
        AErr.Pos := Pos('LAMBDA(', CsfAsciiUpper(AText));
        if AErr.Pos = 0 then AErr.Pos := 1;
        AErr.Msg := 'LAMBDA: 引数の名前（重ならない名前）と、最後の計算の形が正しくありません';
        Exit(False);
      end;
    end;
    if X.Kind = nkCall then
    begin
      Def := FEv.Registry.Find(X.Text);
      if (Def <> nil) and ((Length(X.Kids) < Def.MinArgs) or ((Def.MaxArgs >= 0) and (Length(X.Kids) > Def.MaxArgs))) then
      begin
        AErr.Pos := Pos(X.Text + '(', CsfAsciiUpper(AText));
        if AErr.Pos = 0 then AErr.Pos := 1;
        AErr.Msg := X.Text + ': 引数の数が正しくありません';
        Exit(False);
      end;
    end;
    for I := 0 to High(X.Kids) do
      if not Walk(X.Kids[I]) then Exit(False);
  end;

begin
  AErr.Pos := 0;
  AErr.Msg := '';
  if (AText = '') or (AText[1] <> '=') then
  begin
    AErr.Pos := 1;
    AErr.Msg := '式は = で始めます';
    Exit(False);
  end;
  if not CsfParse(AText, N, AErr) then Exit(False);
  try
    Result := Walk(N);
  finally
    N.Free;
  end;
end;

function TCsfEngine.FormulaSource(ASheet, ACol, ARow: Integer): string;
var
  C: TCsfFormulaCell;
begin
  if FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), C) then Result := C.Source else Result := '';
end;

function TCsfEngine.UnresolvedCount(ASheet, ACol, ARow: Integer): Integer;
var
  C: TCsfFormulaCell;
begin
  if FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), C) then Result := C.Unres else Result := 0;
end;

{ ---------- 名前の定義（E15） ---------- }

function TCsfEngine.NameKey(AScope: Integer; const AUpper: string): string;
begin
  Result := IntToStr(AScope) + ':' + AUpper;
end;

{ 式のシート ASheet から見た名前：シートの名前 → ブックの名前 }
function TCsfEngine.FindName(const AUpper: string; ASheet: Integer): TCsfName;
begin
  if FNameMap.Count = 0 then Exit(nil);
  if (ASheet >= 0) and FNameMap.TryGetValue(NameKey(ASheet, AUpper), Result) then Exit;
  if not FNameMap.TryGetValue(NameKey(-1, AUpper), Result) then Result := nil;
end;

function TCsfEngine.EvalName(const AKey: string; ASheet, ACol, ARow: Integer): TCsfValue;
var
  Nm: TCsfName;
begin
  Nm := FindName(AKey, ASheet);
  if (Nm = nil) or (Nm.Comp = nil) or (FNameDepth >= 32) then Exit(CsfErr(ecName));   // 未定義・名前の循環
  Inc(FNameDepth);
  try
    Result := FEv.EvalRaw(Nm.Comp, ASheet, ACol, ARow);
  finally
    Dec(FNameDepth);
  end;
end;

function TCsfEngine.NameRefFn(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
var
  V: TCsfValue;
begin
  Result := False;
  ARef := Default(TCsfRef);
  if (AName = '') or (FindName(CsfAsciiUpper(AName), ASheet) = nil) then Exit;
  V := EvalName(CsfAsciiUpper(AName), ASheet, ACol, ARow);
  if V.Kind = vkRange then
  begin
    ARef := V.Ref;
    Result := ARef.Sheet < CsfVirtualBase;
  end
  else if V.FromCell and (V.Ref.Sheet >= 0) and (V.Ref.Sheet < CsfVirtualBase) then
  begin
    ARef := V.Ref;
    Result := True;
  end;
end;

{ 名前の定義の、シート名のない参照の、シート：シートの名前なら、そのシート。ブックの名前なら、先頭のシート }
function TCsfEngine.HomeSheetName(AScope: Integer): string;
var
  I: Integer;
begin
  Result := '';
  if AScope >= 0 then Exit(FHost.SheetName(AScope));
  for I := 0 to FHost.SheetCount - 1 do
  begin
    Result := FHost.SheetName(I);
    if Result <> '' then Exit;
  end;
end;

function TCsfEngine.EvalAt(ASheet, ACol, ARow: Integer; const AText: string): TCsfValue;
var
  N: TCsfNode;
  Er: TCsfParseError;
  Comp: TCsfCompiled;
begin
  if not CsfParse(AText, N, Er) then Exit(CsfErr(ecValue));
  try
    Comp := FPool.Compile(N, ACol, ARow);
  finally
    N.Free;
  end;
  Result := FEv.Eval(Comp, ASheet, ACol, ARow);
end;

function TCsfEngine.CompileDef(const AText: string): TCsfCompiled;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  Result := nil;
  if not CsfParse(AText, N, Er) then Exit;
  try
    Result := FPool.Compile(N, 0, 0);
  finally
    N.Free;
  end;
end;

function TCsfEngine.StoreName(const AName: string; AScope: Integer; const AText: string; AHidden: Boolean): Boolean;
var
  Nm: TCsfName;
  U: string;
begin
  U := CsfAsciiUpper(AName);
  if not FNameMap.TryGetValue(NameKey(AScope, U), Nm) then
  begin
    Nm := TCsfName.Create;
    Nm.Name := AName;
    Nm.Key := U;
    Nm.Scope := AScope;
    FNames.Add(Nm);
    FNameMap.Add(NameKey(AScope, U), Nm);
  end
  else if (Nm.Text = AText) and (Nm.Hidden = AHidden) then
    Exit(True);                      // 同じ定義：計算し直さない
  Nm.Text := AText;
  Nm.Hidden := AHidden;
  Nm.Comp := CompileDef(AText);
  NamesChanged(U);
  Result := True;
end;

function TCsfEngine.DefineName(const AName, ADef: string; AScope: Integer): Boolean;
var
  T: string;
  Er: TCsfParseError;
begin
  Result := False;
  if (AScope < -1) or not CsfIsValidName(AName) then Exit;
  if (AScope >= 0) and (HomeSheetName(AScope) = '') then Exit;
  T := Trim(ADef);
  if T = '' then Exit;
  if T[1] <> '=' then T := '=' + T;
  if not CheckText(T, Er) then Exit;
  T := CsfQualifyFormula(T, HomeSheetName(AScope));
  Result := StoreName(AName, AScope, T, False);
end;

procedure TCsfEngine.LoadName(const AName, ADef: string; AScope: Integer; AHidden: Boolean);
var
  T: string;
begin
  T := Trim(ADef);
  if (AName = '') or (T = '') then Exit;
  if T[1] <> '=' then T := '=' + T;
  StoreName(AName, AScope, T, AHidden);
end;

function TCsfEngine.DeleteName(const AName: string; AScope: Integer): Boolean;
var
  Nm: TCsfName;
  K: string;
begin
  K := NameKey(AScope, CsfAsciiUpper(AName));
  Result := FNameMap.TryGetValue(K, Nm);
  if not Result then Exit;
  FNameMap.Remove(K);
  FNames.Remove(Nm);
  K := Nm.Key;
  Nm.Free;
  NamesChanged(K);
end;

{ 式の文字を、入れ替える（名前の変更）。位置は、同じ }
procedure TCsfEngine.ReplaceSource(C: TCsfFormulaCell; const AText: string);
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  if not CsfParse(AText, N, Er) then Exit;
  try
    C.Comp := FPool.Compile(N, C.Col, C.Row);
  finally
    N.Free;
  end;
  C.Source := AText;
end;

function TCsfEngine.RenameName(const AOld, ANew: string; AScope: Integer): Boolean;
var
  Nm, M: TCsfName;
  OldU, NewU, S: string;
  I, J: Integer;
  C: TCsfFormulaCell;
  Has, Ch: Boolean;
begin
  Result := False;
  OldU := CsfAsciiUpper(AOld);
  NewU := CsfAsciiUpper(ANew);
  if not FNameMap.TryGetValue(NameKey(AScope, OldU), Nm) then Exit;
  if not CsfIsValidName(ANew) then Exit;
  if (NewU <> OldU) and FNameMap.ContainsKey(NameKey(AScope, NewU)) then Exit;
  FNameMap.Remove(NameKey(AScope, OldU));
  Nm.Name := ANew;
  Nm.Key := NewU;
  FNameMap.Add(NameKey(AScope, NewU), Nm);
  BeginUpdate;
  try
    { 使う式：シートの名前なら、そのシートの式だけ。ブックの名前なら、同じ名前のシートの名前がないシートの式 }
    for I := 0 to FOwned.Count - 1 do
    begin
      C := TCsfFormulaCell(FOwned[I]);
      if C.Dead then Continue;
      if (AScope >= 0) and (C.Sheet <> AScope) then Continue;
      if (AScope < 0) and FNameMap.ContainsKey(NameKey(C.Sheet, OldU)) then Continue;
      Has := False;
      for J := 0 to High(C.Names) do
        if C.Names[J] = OldU then begin Has := True; Break; end;
      if not Has then Continue;
      S := CsfRenameNameInFormula(C.Source, AOld, ANew, Ch);
      if Ch then ReplaceSource(C, S);
    end;
    { ほかの名前の定義 }
    for I := 0 to FNames.Count - 1 do
    begin
      M := TCsfName(FNames[I]);
      if (M = Nm) or ((AScope >= 0) and (M.Scope <> AScope)) then Continue;
      S := CsfRenameNameInFormula(M.Text, AOld, ANew, Ch);
      if Ch then
      begin
        M.Text := S;
        M.Comp := CompileDef(S);
      end;
    end;
    NamesChanged(OldU);
    if NewU <> OldU then NamesChanged(NewU);
  finally
    EndUpdate;
  end;
  Result := True;
end;

{ その名前を使う式を、組み立て直して、計算し直す }
procedure TCsfEngine.NamesChanged(const AUpper: string);
var
  I, J: Integer;
  C: TCsfFormulaCell;
  Any: Boolean;
begin
  Any := False;
  for I := 0 to FOwned.Count - 1 do
  begin
    C := TCsfFormulaCell(FOwned[I]);
    if C.Dead then Continue;
    for J := 0 to High(C.Names) do
      if C.Names[J] = AUpper then
      begin
        Analyze(C);
        Touch(C, True);
        Any := True;
        Break;
      end;
  end;
  if not Any then Exit;
  DrainQueue;
  AfterChange;
end;

function TCsfEngine.NameText(const AName: string; AScope: Integer): string;
var
  Nm: TCsfName;
begin
  if FNameMap.TryGetValue(NameKey(AScope, CsfAsciiUpper(AName)), Nm) then Result := Nm.Text else Result := '';
end;

function TCsfEngine.SetNameText(const AName: string; AScope: Integer; const AText: string): Boolean;
var
  Nm: TCsfName;
begin
  Result := FNameMap.TryGetValue(NameKey(AScope, CsfAsciiUpper(AName)), Nm);
  if Result then StoreName(Nm.Name, AScope, AText, Nm.Hidden);
end;

function TCsfEngine.NameCount: Integer;
begin
  Result := FNames.Count;
end;

procedure TCsfEngine.NameAt(AIndex: Integer; out AName: string; out AScope: Integer; out AText: string;
  out AHidden: Boolean);
var
  Nm: TCsfName;
begin
  Nm := TCsfName(FNames[AIndex]);
  AName := Nm.Name;
  AScope := Nm.Scope;
  AText := Nm.Text;
  AHidden := Nm.Hidden;
end;

function TCsfEngine.NameRange(const AName: string; ASheet: Integer; out ARect: TCsfRect): Boolean;
var
  R: TCsfRef;
begin
  Result := NameRefFn(AName, ASheet, 0, 0, R);
  if Result then
  begin
    ARect.Sheet := R.Sheet; ARect.C1 := R.C1; ARect.R1 := R.R1; ARect.C2 := R.C2; ARect.R2 := R.R2;
  end;
end;

procedure TCsfEngine.AdjustNames(const AEdit: TCsfEdit);
var
  I: Integer;
  Nm: TCsfName;
  S: string;
  Ch: Boolean;
  Keys: array of string;
begin
  SetLength(Keys, 0);
  for I := 0 to FNames.Count - 1 do
  begin
    Nm := TCsfName(FNames[I]);
    S := CsfAdjustFormula(Nm.Text, HomeSheetName(Nm.Scope), AEdit, Ch);
    if not Ch then Continue;
    Nm.Text := S;
    Nm.Comp := CompileDef(S);
    SetLength(Keys, Length(Keys) + 1);
    Keys[High(Keys)] := Nm.Key;
  end;
  if Length(Keys) = 0 then Exit;
  BeginUpdate;
  try
    for I := 0 to High(Keys) do NamesChanged(Keys[I]);
  finally
    EndUpdate;
  end;
end;

{ 段階 P2：位置の移り先（0 そのまま・1 動く・2 消える）。TCsSheetData.ShiftCells と同じ決め }
function EditMovePos(const E: TCsfEdit; ACol, ARow: Integer; out NC, NR: Integer): Integer;
begin
  NC := ACol;
  NR := ARow;
  Result := 0;
  case E.Kind of
    ekInsertRows: if ARow >= E.At then begin NR := ARow + E.Count; Result := 1; end;
    ekDeleteRows:
      if ARow >= E.At + E.Count then begin NR := ARow - E.Count; Result := 1; end
      else if ARow >= E.At then Result := 2;
    ekInsertCols: if ACol >= E.At then begin NC := ACol + E.Count; Result := 1; end;
    ekDeleteCols:
      if ACol >= E.At + E.Count then begin NC := ACol - E.Count; Result := 1; end
      else if ACol >= E.At then Result := 2;
    ekShiftDown:
      if (ACol >= E.Col1) and (ACol <= E.Col2) and (ARow >= E.Row1) then begin NR := ARow + E.Count; Result := 1; end;
    ekShiftUp:
      if (ACol >= E.Col1) and (ACol <= E.Col2) then
        if ARow >= E.Row1 + E.Count then begin NR := ARow - E.Count; Result := 1; end
        else if ARow >= E.Row1 then Result := 2;
    ekShiftRight:
      if (ARow >= E.Row1) and (ARow <= E.Row2) and (ACol >= E.Col1) then begin NC := ACol + E.Count; Result := 1; end;
    ekShiftLeft:
      if (ARow >= E.Row1) and (ARow <= E.Row2) then
        if ACol >= E.Col1 + E.Count then begin NC := ACol - E.Count; Result := 1; end
        else if ACol >= E.Col1 then Result := 2;
  end;
  if (Result = 1) and ((NC < 0) or (NC >= CsfMaxCols) or (NR < 0) or (NR >= CsfMaxRows)) then Result := 2;
end;

function TCsfEngine.ApplyEdit(const AEdit: TCsfEdit; AHostMoved: Boolean): TCsfShiftChanges;
type
  TEnt = record
    Sheet, OCol, ORow, NCol, NRow, FR, FC: Integer;
    Del, TextCh, Keep: Boolean;
    Comp: TCsfCompiled;
    Src: string;
  end;
var
  Ents: array of TEnt;
  Keys: array of Int64;
  Homes: array of string;
  HomeOk: array of Boolean;
  NE, NCh, I, ESheet, M, NC, NR: Integer;
  C: TCsfFormulaCell;
  T: TCsfNode;
  Home, Src: string;
  Hit, Ch, CanKeep, AnyKeep: Boolean;
  Comp: TCsfCompiled;

  { A2：この式の値は、変更で変わらないか（結果を持ったまま置く） }
  function KeepOf: Boolean;
  begin
    Result := CanKeep and not C.Volatile and not C.UsesHost and (C.Unres = 0) and not C.Pending and not C.Need and
      not C.Circ and (C.SpillRows = 0) and (C.SpillCols = 0) and (C.FixedRows = 0) and (C.FixedCols = 0) and
      (C.PrevArr = nil) and not C.HasTrig and not C.InRedo and (Length(C.Names) = 0) and
      CsfEditKeepsValue(C.Comp.Root, Home, AEdit, C.Col, C.Row, NC - C.Col, NR - C.Row, C.Sheet = ESheet);
    if Result then
    begin
      C.KeepGen := FKeepGen;      // もとの式も（外すときの知らせで、計算待ちにしない）
      AnyKeep := True;
      Inc(CsfKeepHits);
    end;
  end;

  procedure AddEnt(ADel, ATextCh: Boolean);
  begin
    if NE >= Length(Ents) then SetLength(Ents, NE * 2 + 16);
    Ents[NE].Sheet := C.Sheet;
    Ents[NE].OCol := C.Col;
    Ents[NE].ORow := C.Row;
    Ents[NE].NCol := NC;
    Ents[NE].NRow := NR;
    Ents[NE].FR := C.FixedRows;
    Ents[NE].FC := C.FixedCols;
    Ents[NE].Del := ADel;
    Ents[NE].TextCh := ATextCh;
    Ents[NE].Keep := (not ADel) and KeepOf;
    Ents[NE].Comp := Comp;
    Ents[NE].Src := Src;
    Inc(NE);
  end;

begin
  Result := nil;
  if not (AEdit.Kind in [ekInsertRows .. ekShiftLeft]) then Exit;
  ESheet := FHost.SheetIndexOf(AEdit.Sheet);
  { A2：ホストが結果も一緒に動かし、更新の中（窓を閉じる EndUpdate がある）なら、値が変わらない式を、計算し直さない }
  CanKeep := CsfKeepValues and AHostMoved and (FUpdateDepth > 0) and
    (AEdit.Kind in [ekInsertRows, ekDeleteRows, ekInsertCols, ekDeleteCols]);
  AnyKeep := False;
  FKeepOn := False;              // 前の窓は、閉じる
  Inc(FKeepGen);
  { 式のセルを、位置の順に見る（計算の順を、毎回同じにする） }
  Keys := FCells.Keys.ToArray;
  if Length(Keys) > 1 then specialize TArrayHelper<Int64>.Sort(Keys);
  Homes := nil;
  HomeOk := nil;
  NE := 0;
  for I := 0 to High(Keys) do
  begin
    C := FCells[Keys[I]];
    Comp := nil;
    Src := '';
    if C.Sheet = ESheet then M := EditMovePos(AEdit, C.Col, C.Row, NC, NR)
    else
    begin
      M := 0;
      NC := C.Col;
      NR := C.Row;
    end;
    if M = 2 then
    begin
      AddEnt(True, False);
      Continue;
    end;
    if C.Sheet >= Length(Homes) then
    begin
      SetLength(Homes, C.Sheet + 1);
      SetLength(HomeOk, C.Sheet + 1);
    end;
    if not HomeOk[C.Sheet] then
    begin
      Homes[C.Sheet] := FHost.SheetName(C.Sheet);
      HomeOk[C.Sheet] := True;
    end;
    Home := Homes[C.Sheet];
    { 速い道：行・列の挿入と削除で、参照が式と一緒に動く（相対の木が変わらない）なら、木を写さない。
      文字は、変わったときだけ、相対の木から書く（CsfAdjustTree の道と同じ結果） }
    if CsfFastEdit and CsfEditKeepsRelative(C.Comp.Root, Home, AEdit, C.Col, C.Row, NC - C.Col, NR - C.Row, Ch) then
    begin
      Inc(CsfFastEditHits);
      if (M = 0) and not Ch then Continue;
      Comp := C.Comp;
      if Ch then Src := CsfUnparse(C.Comp, NC, NR) else Src := C.Source;
      AddEnt(False, Ch);
      Continue;
    end;
    Hit := CsfRefsSheet(C.Comp.Root, Home, AEdit.Sheet);
    if (M = 0) and not Hit then Continue;
    { 相対の木を写して、もとの位置の絶対の座標にし、参照を直す }
    T := C.Comp.Root.Clone;
    try
      CsfMakeAbsolute(T, C.Col, C.Row);
      Ch := Hit and CsfAdjustTree(T, Home, AEdit);
      if (M = 0) and not Ch then Continue;
      if CsfSameRelative(T, C.Comp.Root, NC, NR) then Comp := C.Comp
      else Comp := FPool.Compile(T, NC, NR);
      if Ch then Src := CsfUnparse(T, 0, 0) else Src := C.Source;
    finally
      T.Free;
    end;
    AddEnt(False, Ch);
  end;
  if NE = 0 then Exit;
  if AnyKeep then FKeepOn := True;
  { 先に、全部を、もとの位置から外す（動いた先に、別の式があることがある）。それから、新しい位置に置く }
  BeginUpdate;
  try
    for I := 0 to NE - 1 do ClearFormula(Ents[I].Sheet, Ents[I].OCol, Ents[I].ORow);
    SetLength(Result, NE);
    NCh := 0;
    for I := 0 to NE - 1 do
      if not Ents[I].Del then
      begin
        FPlaceKeep := Ents[I].Keep;
        try
          PlaceFormula(Ents[I].Sheet, Ents[I].NCol, Ents[I].NRow, Ents[I].Comp, Ents[I].Src, Ents[I].FR, Ents[I].FC);
        finally
          FPlaceKeep := False;
        end;
        if Ents[I].TextCh then
        begin
          Result[NCh].Sheet := Ents[I].Sheet;
          Result[NCh].Col := Ents[I].NCol;
          Result[NCh].Row := Ents[I].NRow;
          Result[NCh].Source := Ents[I].Src;
          Inc(NCh);
        end;
      end;
    SetLength(Result, NCh);
  finally
    EndUpdate;
  end;
end;

function TCsfEngine.TranslatedSource(ASheet, ACol, ARow, ADestCol, ADestRow: Integer; const ASource: string;
  out AText: string): Boolean;
var
  C: TCsfFormulaCell;
  Ch: Boolean;
  H: TCsfHint;
begin
  Result := False;
  AText := '';
  if not FCells.TryGetValue(CsfDepKey(ASheet, ACol, ARow), C) or (C.Source <> ASource) then Exit;
  if (ADestCol < 0) or (ADestCol >= CsfMaxCols) or (ADestRow < 0) or (ADestRow >= CsfMaxRows) then Exit;
  Ch := False;
  if not CsfRelocateOk(C.Comp.Root, ADestCol, ADestRow, ADestCol - ACol, ADestRow - ARow, Ch) then Exit;
  if Ch then AText := CsfUnparse(C.Comp, ADestCol, ADestRow) else AText := ASource;
  if FHints.Count >= 1000000 then FHints.Clear;
  H.Comp := C.Comp;
  H.Text := AText;
  FHints.AddOrSetValue(CsfDepKey(ASheet, ADestCol, ADestRow), H);
  Result := True;
end;

procedure TCsfEngine.ClearNames;
var
  I: Integer;
  Keys: array of string;
begin
  SetLength(Keys, FNames.Count);
  for I := 0 to FNames.Count - 1 do
  begin
    Keys[I] := TCsfName(FNames[I]).Key;
    TObject(FNames[I]).Free;
  end;
  FNames.Clear;
  FNameMap.Clear;
  BeginUpdate;
  try
    for I := 0 to High(Keys) do NamesChanged(Keys[I]);
  finally
    EndUpdate;
  end;
end;

{ 段階 F5（条件付き書式）：計算の道の並びを変えないよう、ユニットの終わりに置く }
function TCsfEngine.CompileAt(ACol, ARow: Integer; const AText: string): TObject;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  Result := nil;
  if not CsfParse(AText, N, Er) then Exit;
  try
    Result := FPool.Compile(N, ACol, ARow);
  finally
    N.Free;
  end;
end;

function TCsfEngine.EvalComp(AComp: TObject; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  if AComp = nil then Exit(CsfErr(ecValue));
  Result := FEv.Eval(TCsfCompiled(AComp), ASheet, ACol, ARow);
  if Result.Kind = vkArray then Result := CsfArrGet(Result.Arr, 0, 0);
end;

end.
