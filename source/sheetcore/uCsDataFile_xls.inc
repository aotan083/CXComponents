{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ ---------- 段階 F10：xls（Excel 97〜2003。BIFF8）の読み書き（試験仕様 TCsheet_TestSpec.md 34 章） ----------
  uCsDataFile の終わりで読み込む。速さは目指さない（機能の比べ 7.1）。
  入れ物は OLE2 の複合ファイル（ストリーム Workbook）。中身は BIFF8 のレコードの並び。
  式は、トークン（ptg）の逆ポーランドの並び。BIFF8 の表にない関数は、アドインの名前で書く（Excel 2007 からの関数は _xlfn. を付ける。
  分析ツールの関数は、そのままの名前。Excel が xls に保存するときと同じ） }

const
  XsMaxRows = 65536;
  XsMaxCols = 256;
  XsMaxRec = 8224;                 // レコードの中身の最大（超えるものは CONTINUE に分ける）
  XsFree = $FFFFFFFF;
  XsEnd = $FFFFFFFE;
  XsFatSect = $FFFFFFFD;
  XsDifSect = $FFFFFFFC;
  XsOleSig: RawByteString = #$D0#$CF#$11#$E0#$A1#$B1#$1A#$E1;
  { 組み込みの関数：名前:番号:引数の最小:最大 }
  XsFuncText =
    'COUNT:0:0:30|IF:1:2:3|ISNA:2:1:1|ISERROR:3:1:1|SUM:4:0:30|AVERAGE:5:1:30|MIN:6:1:30|MAX:7:1:30|ROW:8:0:1|' +
    'COLUMN:9:0:1|NA:10:0:0|NPV:11:2:30|STDEV:12:1:30|DOLLAR:13:1:2|FIXED:14:1:3|SIN:15:1:1|COS:16:1:1|TAN:17:1:1|' +
    'ATAN:18:1:1|PI:19:0:0|SQRT:20:1:1|EXP:21:1:1|LN:22:1:1|LOG10:23:1:1|ABS:24:1:1|INT:25:1:1|SIGN:26:1:1|ROUND:27:2:2|' +
    'LOOKUP:28:2:3|INDEX:29:2:4|REPT:30:2:2|MID:31:3:3|LEN:32:1:1|VALUE:33:1:1|TRUE:34:0:0|FALSE:35:0:0|AND:36:1:30|' +
    'OR:37:1:30|NOT:38:1:1|MOD:39:2:2|DCOUNT:40:3:3|DSUM:41:3:3|DAVERAGE:42:3:3|DMIN:43:3:3|DMAX:44:3:3|DSTDEV:45:3:3|' +
    'VAR:46:1:30|DVAR:47:3:3|TEXT:48:2:2|LINEST:49:1:4|TREND:50:1:4|LOGEST:51:1:4|GROWTH:52:1:4|PV:56:3:5|FV:57:3:5|' +
    'NPER:58:3:5|PMT:59:3:5|RATE:60:3:6|MIRR:61:3:3|IRR:62:1:2|RAND:63:0:0|MATCH:64:2:3|DATE:65:3:3|TIME:66:3:3|' +
    'DAY:67:1:1|MONTH:68:1:1|YEAR:69:1:1|WEEKDAY:70:1:2|HOUR:71:1:1|MINUTE:72:1:1|SECOND:73:1:1|NOW:74:0:0|AREAS:75:1:1|' +
    'ROWS:76:1:1|COLUMNS:77:1:1|OFFSET:78:3:5|SEARCH:82:2:3|TRANSPOSE:83:1:1|TYPE:86:1:1|ATAN2:97:2:2|ASIN:98:1:1|' +
    'ACOS:99:1:1|CHOOSE:100:2:30|HLOOKUP:101:3:4|VLOOKUP:102:3:4|ISREF:105:1:1|LOG:109:1:2|CHAR:111:1:1|LOWER:112:1:1|' +
    'UPPER:113:1:1|PROPER:114:1:1|LEFT:115:1:2|RIGHT:116:1:2|EXACT:117:2:2|TRIM:118:1:1|REPLACE:119:4:4|' +
    'SUBSTITUTE:120:3:4|CODE:121:1:1|FIND:124:2:3|CELL:125:1:2|ISERR:126:1:1|ISTEXT:127:1:1|ISNUMBER:128:1:1|' +
    'ISBLANK:129:1:1|T:130:1:1|N:131:1:1|DATEVALUE:140:1:1|TIMEVALUE:141:1:1|SLN:142:3:3|SYD:143:4:4|DDB:144:4:5|' +
    'INDIRECT:148:1:2|CLEAN:162:1:1|MDETERM:163:1:1|MINVERSE:164:1:1|MMULT:165:2:2|IPMT:167:4:6|PPMT:168:4:6|' +
    'COUNTA:169:0:30|PRODUCT:183:0:30|FACT:184:1:1|DPRODUCT:189:3:3|ISNONTEXT:190:1:1|STDEVP:193:1:30|VARP:194:1:30|' +
    'DSTDEVP:195:3:3|DVARP:196:3:3|TRUNC:197:1:2|ISLOGICAL:198:1:1|DCOUNTA:199:3:3|FINDB:205:2:3|SEARCHB:206:2:3|' +
    'REPLACEB:207:4:4|LEFTB:208:1:2|RIGHTB:209:1:2|MIDB:210:3:3|LENB:211:1:1|ROUNDUP:212:2:2|ROUNDDOWN:213:2:2|' +
    'ASC:214:1:1|JIS:215:1:1|RANK:216:2:3|ADDRESS:219:2:5|DAYS360:220:2:3|TODAY:221:0:0|VDB:222:5:7|MEDIAN:227:1:30|' +
    'SUMPRODUCT:228:1:30|SINH:229:1:1|COSH:230:1:1|TANH:231:1:1|ASINH:232:1:1|ACOSH:233:1:1|ATANH:234:1:1|DGET:235:3:3|' +
    'INFO:244:1:1|DB:247:4:5|FREQUENCY:252:2:2|ERROR.TYPE:261:1:1|AVEDEV:269:1:30|BETADIST:270:3:5|GAMMALN:271:1:1|' +
    'BETAINV:272:3:5|BINOMDIST:273:4:4|CHIDIST:274:2:2|CHIINV:275:2:2|COMBIN:276:2:2|CONFIDENCE:277:3:3|' +
    'CRITBINOM:278:3:3|EVEN:279:1:1|EXPONDIST:280:3:3|FDIST:281:3:3|FINV:282:3:3|FISHER:283:1:1|FISHERINV:284:1:1|' +
    'FLOOR:285:2:2|GAMMADIST:286:4:4|GAMMAINV:287:3:3|CEILING:288:2:2|HYPGEOMDIST:289:4:4|LOGNORMDIST:290:3:3|' +
    'LOGINV:291:3:3|NEGBINOMDIST:292:3:3|NORMDIST:293:4:4|NORMSDIST:294:1:1|NORMINV:295:3:3|NORMSINV:296:1:1|' +
    'STANDARDIZE:297:3:3|ODD:298:1:1|PERMUT:299:2:2|POISSON:300:3:3|TDIST:301:3:3|WEIBULL:302:4:4|SUMXMY2:303:2:2|' +
    'SUMX2MY2:304:2:2|SUMX2PY2:305:2:2|CHITEST:306:2:2|CORREL:307:2:2|COVAR:308:2:2|FORECAST:309:3:3|FTEST:310:2:2|' +
    'INTERCEPT:311:2:2|PEARSON:312:2:2|RSQ:313:2:2|STEYX:314:2:2|SLOPE:315:2:2|TTEST:316:4:4|PROB:317:3:4|' +
    'DEVSQ:318:1:30|GEOMEAN:319:1:30|HARMEAN:320:1:30|SUMSQ:321:0:30|KURT:322:1:30|SKEW:323:1:30|ZTEST:324:2:3|' +
    'LARGE:325:2:2|SMALL:326:2:2|QUARTILE:327:2:2|PERCENTILE:328:2:2|PERCENTRANK:329:2:3|MODE:330:1:30|' +
    'TRIMMEAN:331:2:2|TINV:332:2:2|CONCATENATE:336:1:30|POWER:337:2:2|RADIANS:342:1:1|DEGREES:343:1:1|' +
    'SUBTOTAL:344:2:30|SUMIF:345:2:3|COUNTIF:346:2:2|COUNTBLANK:347:1:1|ISPMT:350:4:4|DATEDIF:351:3:3|' +
    'DATESTRING:352:1:1|NUMBERSTRING:353:2:2|ROMAN:354:1:2|GETPIVOTDATA:358:2:30|HYPERLINK:359:1:2|PHONETIC:360:1:1|' +
    'AVERAGEA:361:1:30|MAXA:362:1:30|MINA:363:1:30|STDEVPA:364:1:30|VARPA:365:1:30|STDEVA:366:1:30|VARA:367:1:30|' +
    'BAHTTEXT:368:1:1';
  { 分析ツール（Excel 2003 のアドイン）の関数：アドインの名前に _xlfn. を付けない }
  XsAtpText = ' ACCRINT ACCRINTM AMORDEGRC AMORLINC BESSELI BESSELJ BESSELK BESSELY BIN2DEC BIN2HEX BIN2OCT COMPLEX CONVERT ' +
    'COUPDAYBS COUPDAYS COUPDAYSNC COUPNCD COUPNUM COUPPCD CUMIPMT CUMPRINC DEC2BIN DEC2HEX DEC2OCT DELTA DISC DOLLARDE ' +
    'DOLLARFR DURATION EDATE EFFECT EOMONTH ERF ERFC FACTDOUBLE FVSCHEDULE GCD GESTEP HEX2BIN HEX2DEC HEX2OCT IMABS ' +
    'IMAGINARY IMARGUMENT IMCONJUGATE IMCOS IMDIV IMEXP IMLN IMLOG10 IMLOG2 IMPOWER IMPRODUCT IMREAL IMSIN IMSQRT IMSUB ' +
    'IMSUM INTRATE ISEVEN ISODD LCM MDURATION MROUND MULTINOMIAL NETWORKDAYS NOMINAL OCT2BIN OCT2DEC OCT2HEX ODDFPRICE ' +
    'ODDFYIELD ODDLPRICE ODDLYIELD PRICE PRICEDISC PRICEMAT QUOTIENT RANDBETWEEN RECEIVED SERIESSUM SQRTPI TBILLEQ ' +
    'TBILLPRICE TBILLYIELD WEEKNUM WORKDAY XIRR XNPV YEARFRAC YIELD YIELDDISC YIELDMAT ';
  { 引数を配列（A）で受ける関数：引数の中の参照・演算を、配列の型のトークンにする }
  XsArrFuncs = ' SUMPRODUCT MMULT MDETERM MINVERSE TRANSPOSE LINEST LOGEST TREND GROWTH FREQUENCY SUMX2MY2 SUMX2PY2 SUMXMY2 ' +
    'CORREL COVAR PEARSON RSQ SLOPE INTERCEPT STEYX FORECAST TTEST FTEST CHITEST PROB ';
  { 参照を返す関数（関数の引数のときは、参照の型のトークンにする） }
  XsRefFuncs = ' OFFSET INDIRECT INDEX CHOOSE IF ';

var
  GXsFuncs: TStringList = nil;     // 名前 → 番号 * 65536 + 最小 * 256 + 最大（Objects）
  GXsFuncById: array[0..400] of string;

procedure XsInitFuncs;
var
  Parts, F: TStringDynArray;
  I, Id: Integer;
begin
  if GXsFuncs <> nil then Exit;
  GXsFuncs := TStringList.Create;
  GXsFuncs.CaseSensitive := True;
  Parts := SplitString(XsFuncText, '|');
  for I := 0 to High(Parts) do
  begin
    F := SplitString(Parts[I], ':');
    Id := StrToInt(F[1]);
    GXsFuncs.AddObject(F[0], TObject(PtrInt(Id * 65536 + StrToInt(F[2]) * 256 + StrToInt(F[3]))));
    if Id <= High(GXsFuncById) then GXsFuncById[Id] := F[0];
  end;
  GXsFuncs.Sorted := True;
end;

{ 組み込みの関数なら True（番号・引数の最小と最大） }
function XsFuncOf(const AName: string; out AId, AMin, AMax: Integer): Boolean;
var
  I: Integer;
  V: PtrInt;
begin
  XsInitFuncs;
  Result := GXsFuncs.Find(AName, I);
  if not Result then Exit;
  V := PtrInt(GXsFuncs.Objects[I]);
  AId := V div 65536;
  AMin := (V div 256) and $FF;
  AMax := V and $FF;
end;

function XsInList(const AList, AName: string): Boolean;
begin
  Result := Pos(' ' + AName + ' ', AList) > 0;
end;

{ ---- バイト ---- }

function XsW(V: Word): RawByteString;
begin
  Result := AnsiChar(V and $FF) + AnsiChar(V shr 8);
end;

function XsD(V: Cardinal): RawByteString;
begin
  Result := AnsiChar(V and $FF) + AnsiChar((V shr 8) and $FF) + AnsiChar((V shr 16) and $FF) + AnsiChar(V shr 24);
end;

function XsF(V: Double): RawByteString;
begin
  SetLength(Result, 8);
  Move(V, Result[1], 8);
end;

function XsZ(N: Integer): RawByteString;
begin
  Result := StringOfChar(#0, N);
end;

{ 1 から数えた位置 P の値（外なら 0） }
function XsGetB(const S: RawByteString; P: Integer): Byte; inline;
begin
  if (P >= 1) and (P <= Length(S)) then Result := Ord(S[P]) else Result := 0;
end;

function XsGetW(const S: RawByteString; P: Integer): Word;
begin
  Result := XsGetB(S, P) or (Word(XsGetB(S, P + 1)) shl 8);
end;

function XsGetD(const S: RawByteString; P: Integer): Cardinal;
begin
  Result := XsGetW(S, P) or (Cardinal(XsGetW(S, P + 2)) shl 16);
end;

function XsGetF(const S: RawByteString; P: Integer): Double;
begin
  Result := 0;
  if (P >= 1) and (P + 7 <= Length(S)) then Move(S[P], Result, 8);
end;

{ UTF-8 → UTF-16（長さの数え方は UTF-16 の単位） }
function XsU16(const S: string): UnicodeString;
begin
  Result := UTF8Decode(S);
end;

{ 文字の中身：Latin-1 だけなら 1 バイト（印 0）、でなければ UTF-16（印 1） }
function XsChars(const U: UnicodeString; out AFlags: Byte): RawByteString;
var
  I: Integer;
  Wide: Boolean;
begin
  Wide := False;
  for I := 1 to Length(U) do
    if Ord(U[I]) > $FF then begin Wide := True; Break; end;
  if Wide then
  begin
    AFlags := 1;
    SetLength(Result, Length(U) * 2);
    if U <> '' then Move(U[1], Result[1], Length(U) * 2);
  end
  else
  begin
    AFlags := 0;
    SetLength(Result, Length(U));
    for I := 1 to Length(U) do Result[I] := AnsiChar(Ord(U[I]));
  end;
end;

{ XLUnicodeString（文字の数 2 バイト・印・中身） }
function XsStr16(const S: string): RawByteString;
var
  U: UnicodeString;
  Fl: Byte;
  C: RawByteString;
begin
  U := XsU16(S);
  if Length(U) > 32767 then SetLength(U, 32767);
  C := XsChars(U, Fl);
  Result := XsW(Length(U)) + AnsiChar(Fl) + C;
end;

{ ShortXLUnicodeString（文字の数 1 バイト。255 文字まで） }
function XsStr8(const S: string): RawByteString;
var
  U: UnicodeString;
  Fl: Byte;
  C: RawByteString;
begin
  U := XsU16(S);
  if Length(U) > 255 then SetLength(U, 255);
  C := XsChars(U, Fl);
  Result := AnsiChar(Length(U)) + AnsiChar(Fl) + C;
end;

{ 印と中身（文字の数は別に書く） }
function XsStrNoCch(const S: string): RawByteString;
var
  Fl: Byte;
  C: RawByteString;
begin
  C := XsChars(XsU16(S), Fl);
  Result := AnsiChar(Fl) + C;
end;

{ 中身（P から ACch 文字。印 AFlags）→ UTF-8 }
function XsReadChars(const S: RawByteString; var P: Integer; ACch: Integer; AWide: Boolean): string;
var
  U: UnicodeString;
  I: Integer;
begin
  SetLength(U, Max(0, ACch));
  for I := 1 to ACch do
    if AWide then begin U[I] := WideChar(XsGetW(S, P)); Inc(P, 2); end
    else begin U[I] := WideChar(XsGetB(S, P)); Inc(P); end;
  Result := UTF8Encode(U);
end;

{ XLUnicodeString を読む（P は次へ進む。リッチ・ふりがなの付け足しは飛ばす） }
function XsReadStr16(const S: RawByteString; var P: Integer): string;
var
  N, Runs: Integer;
  Fl: Byte;
  Ext: Cardinal;
begin
  N := XsGetW(S, P);
  Fl := XsGetB(S, P + 2);
  Inc(P, 3);
  Runs := 0;
  Ext := 0;
  if Fl and 8 <> 0 then begin Runs := XsGetW(S, P); Inc(P, 2); end;
  if Fl and 4 <> 0 then begin Ext := XsGetD(S, P); Inc(P, 4); end;
  Result := XsReadChars(S, P, N, Fl and 1 <> 0);
  Inc(P, Runs * 4 + Integer(Ext));
end;

function XsReadStr8(const S: RawByteString; var P: Integer): string;
var
  N: Integer;
  Fl: Byte;
begin
  N := XsGetB(S, P);
  Fl := XsGetB(S, P + 1);
  Inc(P, 2);
  Result := XsReadChars(S, P, N, Fl and 1 <> 0);
end;

{ 改行を LF にそろえる }
function XsLf(const S: string): string;
begin
  Result := StringReplace(StringReplace(S, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]);
end;

{ ---- エラーの値 ---- }

function XsErrCode(const AText: string): Byte;
var
  C: TCsfErrCode;
begin
  Result := $2A;
  if not CsfErrorFromText(AText, C) then Exit;
  case C of
    ecNull: Result := $00;
    ecDiv0: Result := $07;
    ecValue: Result := $0F;
    ecRef: Result := $17;
    ecName: Result := $1D;
    ecNum: Result := $24;
  else
    Result := $2A;                 // #N/A（xls にないエラー：#SPILL! など）
  end;
end;

function XsErrText(ACode: Byte): string;
begin
  case ACode of
    $00: Result := '#NULL!';
    $07: Result := '#DIV/0!';
    $0F: Result := '#VALUE!';
    $17: Result := '#REF!';
    $1D: Result := '#NAME?';
    $24: Result := '#NUM!';
  else
    Result := '#N/A';
  end;
end;

{ ---- OLE2 の複合ファイル ---- }

procedure CsOleWrite(const AFileName, AStreamName: string; const AData: RawByteString; APad: Boolean);
var
  Data, Hdr, Dir, MF, Sect, Out_: RawByteString;
  L, NData, NMini, NCont, F, D, T, I, J, Used, FirstFat, FirstDif, DirSec, MiniFatSec: Integer;
  Fat: array of Cardinal;
  Mini: Boolean;
  Fs: TFileStream;

  procedure SetChain(AStart, ACount: Integer);
  var
    K: Integer;
  begin
    for K := 0 to ACount - 1 do
      if K < ACount - 1 then Fat[AStart + K] := AStart + K + 1 else Fat[AStart + K] := XsEnd;
  end;

  function Entry(const AName: string; AType: Byte; AChild, AStart, ASize: Cardinal): RawByteString;
  var
    U: UnicodeString;
    N: RawByteString;
  begin
    U := XsU16(AName);
    if Length(U) > 31 then SetLength(U, 31);
    N := XsZ(64);
    if U <> '' then Move(U[1], N[1], Length(U) * 2);
    if U <> '' then Result := N + XsW((Length(U) + 1) * 2) else Result := N + XsW(0);
    if AType = 0 then Result := Result + #0#0 else Result := Result + AnsiChar(AType) + #1;     // 黒
    Result := Result + XsD(XsFree) + XsD(XsFree) + XsD(AChild) + XsZ(16) + XsD(0) + XsZ(16) + XsD(AStart) + XsD(ASize) + XsD(0);
  end;

  function Pad512(const S: RawByteString): RawByteString;
  begin
    Result := S;
    if Length(Result) mod 512 <> 0 then Result := Result + XsZ(512 - Length(Result) mod 512);
  end;

begin
  Data := AData;
  L := Length(Data);
  Mini := (not APad) and (L < 4096);
  if not Mini and (L < 4096) then
  begin
    Data := Data + XsZ(4096 - L);
    L := 4096;
  end;
  NMini := 0;
  MiniFatSec := 0;
  if Mini then
  begin
    NMini := Max(1, (L + 63) div 64);
    NCont := (NMini * 64 + 511) div 512;
    MiniFatSec := NCont;
    DirSec := NCont + 1;
    Used := NCont + 2;
  end
  else
  begin
    NCont := (L + 511) div 512;
    DirSec := NCont;
    Used := NCont + 1;
  end;
  { FAT の数（FAT・DIFAT の場所も、FAT で数える） }
  F := 1;
  repeat
    D := 0;
    if F > 109 then D := (F - 109 + 126) div 127;
    T := Used + F + D;
    if F * 128 >= T then Break;
    Inc(F);
  until False;
  FirstFat := Used;
  FirstDif := Used + F;
  SetLength(Fat, F * 128);
  for I := 0 to High(Fat) do Fat[I] := XsFree;
  SetChain(0, NCont);
  if Mini then Fat[MiniFatSec] := XsEnd;
  Fat[DirSec] := XsEnd;
  for I := 0 to F - 1 do Fat[FirstFat + I] := XsFatSect;
  for I := 0 to D - 1 do Fat[FirstDif + I] := XsDifSect;
  { 見出し }
  Hdr := XsOleSig + XsZ(16) + XsW($003E) + XsW($0003) + XsW($FFFE) + XsW(9) + XsW(6) + XsZ(6) + XsD(0) + XsD(F) +
    XsD(DirSec) + XsD(0) + XsD(4096);
  if Mini then Hdr := Hdr + XsD(MiniFatSec) + XsD(1) else Hdr := Hdr + XsD(XsEnd) + XsD(0);
  if D > 0 then Hdr := Hdr + XsD(FirstDif) + XsD(D) else Hdr := Hdr + XsD(XsEnd) + XsD(0);
  for I := 0 to 108 do
    if I < F then Hdr := Hdr + XsD(FirstFat + I) else Hdr := Hdr + XsD(XsFree);
  { 中身 }
  if Mini then Out_ := Hdr + Pad512(Pad512(Data))
  else Out_ := Hdr + Pad512(Data);
  if Mini then
  begin
    MF := '';
    for I := 0 to 127 do
      if I < NMini - 1 then MF := MF + XsD(I + 1)
      else if I = NMini - 1 then MF := MF + XsD(XsEnd)
      else MF := MF + XsD(XsFree);
    Out_ := Out_ + MF;
  end;
  if Mini then
    Dir := Entry('Root Entry', 5, 1, 0, NMini * 64) + Entry(AStreamName, 2, XsFree, 0, Length(AData))
  else
    Dir := Entry('Root Entry', 5, 1, XsEnd, 0) + Entry(AStreamName, 2, XsFree, 0, L);
  Dir := Dir + Entry('', 0, XsFree, 0, 0) + Entry('', 0, XsFree, 0, 0);
  Out_ := Out_ + Dir;
  for I := 0 to F - 1 do
  begin
    Sect := '';
    for J := 0 to 127 do Sect := Sect + XsD(Fat[I * 128 + J]);
    Out_ := Out_ + Sect;
  end;
  for I := 0 to D - 1 do
  begin
    Sect := '';
    for J := 0 to 126 do
      if 109 + I * 127 + J < F then Sect := Sect + XsD(FirstFat + 109 + I * 127 + J) else Sect := Sect + XsD(XsFree);
    if I < D - 1 then Sect := Sect + XsD(FirstDif + I + 1) else Sect := Sect + XsD(XsEnd);
    Out_ := Out_ + Sect;
  end;
  Fs := TFileStream.Create(AFileName, fmCreate);
  try
    if Out_ <> '' then Fs.WriteBuffer(Out_[1], Length(Out_));
  finally
    Fs.Free;
  end;
end;

function XsReadFile(const AFileName: string): RawByteString;
var
  Fs: TFileStream;
begin
  Fs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, Fs.Size);
    if Fs.Size > 0 then Fs.ReadBuffer(Result[1], Fs.Size);
  finally
    Fs.Free;
  end;
end;

{ OLE2 の中のストリーム（名前は大小を問わない）。なければ False。OLE2 でなければ ECsFormat }
function XsOleGet(const F: RawByteString; const AName: string; out AData: RawByteString): Boolean;
var
  SS, MSS, NFat, FirstDir, MiniCut, FirstMini, FirstDif, NDif, S, V, Start, Size, RootStart, RootSize: Cardinal;
  NSect, I, J, K, Base, NL: Integer;
  Difat, Fat, MiniFat: array of Cardinal;
  DirData, MiniStream, Sec: RawByteString;
  U: UnicodeString;

  procedure Bad;
  begin
    CsBad(rsBrokenXlsOLE2CompoundFile);
  end;

  function Sector(AS_: Cardinal): RawByteString;
  var
    Off: Int64;
  begin
    Off := (Int64(AS_) + 1) * SS + 1;
    if Off + SS - 1 > Length(F) then
    begin
      if Off > Length(F) then Bad;
      Result := Copy(F, Off, SS);
      Result := Result + XsZ(SS - Length(Result));
    end
    else Result := Copy(F, Off, SS);
  end;

  function ChainData(AStart: Cardinal): RawByteString;
  var
    X: Cardinal;
    N: Integer;
  begin
    Result := '';
    X := AStart;
    N := 0;
    while X < XsDifSect do
    begin
      if (X >= Cardinal(Length(Fat))) or (N > Length(Fat)) then Bad;
      Result := Result + Sector(X);
      X := Fat[X];
      Inc(N);
    end;
  end;

  procedure AddEntries(const AS_: RawByteString; ACount: Integer; var AArr: array of Cardinal; var AN: Integer);
  var
    Q: Integer;
  begin
    for Q := 0 to ACount - 1 do
    begin
      AArr[AN] := XsGetD(AS_, Q * 4 + 1);
      Inc(AN);
    end;
  end;

begin
  Result := False;
  AData := '';
  if (Length(F) < 512) or (Copy(F, 1, 8) <> XsOleSig) then
    CsBad(rsNotAnXlsFileOLE2Compound);
  SS := Cardinal(1) shl XsGetW(F, 31);
  MSS := Cardinal(1) shl XsGetW(F, 33);
  if ((SS <> 512) and (SS <> 4096)) or (MSS <> 64) then Bad;
  NFat := XsGetD(F, 45);
  FirstDir := XsGetD(F, 49);
  MiniCut := XsGetD(F, 57);
  FirstMini := XsGetD(F, 61);
  FirstDif := XsGetD(F, 69);
  NDif := XsGetD(F, 73);
  NSect := Length(F) div Integer(SS);
  if (NFat = 0) or (NFat > Cardinal(NSect) + 1) then Bad;
  { DIFAT：FAT のセクターの並び }
  SetLength(Difat, NFat);
  K := 0;
  for I := 0 to 108 do
    if K < Integer(NFat) then
    begin
      Difat[K] := XsGetD(F, 77 + I * 4);
      Inc(K);
    end;
  S := FirstDif;
  J := 0;
  while (K < Integer(NFat)) and (S < XsDifSect) and (J <= Integer(NDif)) do
  begin
    Sec := Sector(S);
    for I := 0 to Integer(SS div 4) - 2 do
      if K < Integer(NFat) then
      begin
        Difat[K] := XsGetD(Sec, I * 4 + 1);
        Inc(K);
      end;
    S := XsGetD(Sec, Integer(SS) - 3);
    Inc(J);
  end;
  if K < Integer(NFat) then Bad;
  SetLength(Fat, Int64(NFat) * (SS div 4));
  K := 0;
  for I := 0 to Integer(NFat) - 1 do
  begin
    if Difat[I] >= XsDifSect then Bad;
    AddEntries(Sector(Difat[I]), SS div 4, Fat, K);
  end;
  { ディレクトリ }
  DirData := ChainData(FirstDir);
  if Length(DirData) < 128 then Bad;
  RootStart := XsGetD(DirData, 117);
  RootSize := XsGetD(DirData, 121);
  for I := 0 to Length(DirData) div 128 - 1 do
  begin
    Base := I * 128;
    if XsGetB(DirData, Base + 67) <> 2 then Continue;
    NL := XsGetW(DirData, Base + 65) div 2 - 1;
    if (NL <= 0) or (NL > 31) then Continue;
    SetLength(U, NL);
    for J := 1 to NL do U[J] := WideChar(XsGetW(DirData, Base + (J - 1) * 2 + 1));
    if not SameText(UTF8Encode(U), AName) then Continue;
    Start := XsGetD(DirData, Base + 117);
    Size := XsGetD(DirData, Base + 121);
    if Size < MiniCut then
    begin
      { 小さいストリーム：ミニストリーム（ルートの中）を、ミニ FAT でたどる }
      MiniStream := Copy(ChainData(RootStart), 1, RootSize);
      Sec := ChainData(FirstMini);
      SetLength(MiniFat, Length(Sec) div 4);
      for J := 0 to High(MiniFat) do MiniFat[J] := XsGetD(Sec, J * 4 + 1);
      S := Start;
      J := 0;
      while (S < XsDifSect) and (Cardinal(Length(AData)) < Size) do
      begin
        if (S >= Cardinal(Length(MiniFat))) or (J > Length(MiniFat)) then Bad;
        AData := AData + Copy(MiniStream, Int64(S) * MSS + 1, MSS);
        S := MiniFat[S];
        Inc(J);
      end;
      AData := Copy(AData, 1, Size);
    end
    else
      AData := Copy(ChainData(Start), 1, Size);
    if Cardinal(Length(AData)) < Size then Bad;
    Exit(True);
  end;
end;

function CsOleRead(const AFileName, AStreamName: string; out AData: RawByteString): Boolean;
begin
  Result := XsOleGet(XsReadFile(AFileName), AStreamName, AData);
end;

{ ---- 色の表（56 色。8〜63 番） ---- }

type
  TXsPalette = class
  public
    Rgb: array[0..63] of Cardinal;       // $RRGGBB
    Fixed: array[0..63] of Boolean;      // このファイルで使う色
    Changed: Boolean;
    constructor Create;
    function Index(AColor: TCsColor): Integer;   // 8〜63。既定・なしの色は -1
    function Color(AIndex: Integer): TCsColor;   // 8〜63 以外は CsClDefault
  end;

constructor TXsPalette.Create;
var
  I: Integer;
begin
  inherited Create;
  for I := 0 to 63 do Rgb[I] := XlIndexed[I];
end;

function TXsPalette.Index(AColor: TCsColor): Integer;
var
  C, V: Cardinal;
  I, Best: Integer;
  D, BestD: Int64;
begin
  if (AColor = CsClDefault) or (AColor = CsClNone) then Exit(-1);
  C := CsColorToRGB(AColor);
  V := ((C and $FF) shl 16) or (C and $FF00) or ((C shr 16) and $FF);
  for I := 8 to 63 do
    if Fixed[I] and (Rgb[I] = V) then Exit(I);
  for I := 8 to 63 do
    if Rgb[I] = V then
    begin
      Fixed[I] := True;
      Exit(I);
    end;
  for I := 63 downto 8 do
    if not Fixed[I] then
    begin
      Rgb[I] := V;
      Fixed[I] := True;
      Changed := True;
      Exit(I);
    end;
  { 56 色を超えた：いちばん近い色 }
  Best := 8;
  BestD := High(Int64);
  for I := 8 to 63 do
  begin
    D := Sqr(Int64((Rgb[I] shr 16) and $FF) - ((V shr 16) and $FF)) + Sqr(Int64((Rgb[I] shr 8) and $FF) - ((V shr 8) and $FF)) +
      Sqr(Int64(Rgb[I] and $FF) - (V and $FF));
    if D < BestD then begin BestD := D; Best := I; end;
  end;
  Result := Best;
end;

function TXsPalette.Color(AIndex: Integer): TCsColor;
begin
  if (AIndex < 0) or (AIndex > 63) then Exit(CsClDefault);
  Result := XlRgbToColor(Rgb[AIndex]);
end;

{ シート名の前置き（引用符が要れば付ける） }
function XsSheetPrefix(const AName: string): string;
var
  I, C, R: Integer;
  Q: Boolean;
  U: string;
begin
  Q := (AName = '') or (AName[1] in ['0'..'9']);
  for I := 1 to Length(AName) do
    if not ((AName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Ord(AName[I]) >= $80)) then Q := True;
  if not Q and CsfParseCell(AName, C, R) then Q := True;
  U := UpperCase(AName);
  if not Q and ((U = 'R') or (U = 'C')) then Q := True;
  if not Q and (U <> '') and (U[1] = 'R') then
  begin
    I := 2;
    while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
    if (I <= Length(U)) and (U[I] = 'C') then
    begin
      Inc(I);
      while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
      if I > Length(U) then Q := True;
    end;
  end;
  if Q then Result := '''' + StringReplace(AName, '''', '''''', [rfReplaceAll]) + '''!'
  else Result := AName + '!';
end;

{ ======================  書き出し  ====================== }

type
  { バイトの並びを、少しずつ伸ばして作る }
  TXsBuf = class
  private
    FData: RawByteString;
    FLen: Integer;
  public
    procedure Add(const S: RawByteString);
    procedure Rec(AId: Word; const ABody: RawByteString);          // 8224 バイトを超えたら CONTINUE に分ける
    procedure CharsRecs(AId: Word; const AHead: RawByteString; const U: UnicodeString);
    procedure PutD(APos: Integer; V: Cardinal);                    // 0 から数えた位置
    function Text: RawByteString;
    property Len: Integer read FLen;
  end;

procedure TXsBuf.Add(const S: RawByteString);
var
  N: Integer;
begin
  N := Length(S);
  if N = 0 then Exit;
  if FLen + N > Length(FData) then SetLength(FData, Max(FLen + N, Length(FData) * 2 + 4096));
  Move(S[1], FData[FLen + 1], N);
  Inc(FLen, N);
end;

procedure TXsBuf.Rec(AId: Word; const ABody: RawByteString);
var
  P, N: Integer;
begin
  N := Min(Length(ABody), XsMaxRec);
  Add(XsW(AId) + XsW(N) + Copy(ABody, 1, N));
  P := N + 1;
  while P <= Length(ABody) do
  begin
    N := Min(Length(ABody) - P + 1, XsMaxRec);
    Add(XsW($003C) + XsW(N) + Copy(ABody, P, N));
    Inc(P, N);
  end;
end;

{ 文字を、レコードに分けて書く。最初のレコードは AId で、中身は AHead・印・文字。続きは CONTINUE で、頭に印を置く }
procedure TXsBuf.CharsRecs(AId: Word; const AHead: RawByteString; const U: UnicodeString);
var
  Fl: Byte;
  C, Body: RawByteString;
  P, Sz, Take: Integer;
  Id: Word;
begin
  C := XsChars(U, Fl);
  if Fl = 1 then Sz := 2 else Sz := 1;
  Body := AHead + AnsiChar(Fl);
  Id := AId;
  P := 1;
  repeat
    Take := Min(Length(C) - P + 1, ((XsMaxRec - Length(Body)) div Sz) * Sz);
    Body := Body + Copy(C, P, Take);
    Inc(P, Take);
    Rec(Id, Body);
    Id := $003C;
    Body := AnsiChar(Fl);
  until P > Length(C);
end;

procedure TXsBuf.PutD(APos: Integer; V: Cardinal);
var
  S: RawByteString;
begin
  S := XsD(V);
  Move(S[1], FData[APos + 1], 4);
end;

function TXsBuf.Text: RawByteString;
begin
  Result := Copy(FData, 1, FLen);
end;

{ UTF-16LE のバイト（長さなし） }
function XsU16Bytes(const S: string): RawByteString;
var
  U: UnicodeString;
begin
  U := XsU16(S);
  SetLength(Result, Length(U) * 2);
  if U <> '' then Move(U[1], Result[1], Length(U) * 2);
end;

{ 罫線の種類 → BIFF の番号 }
const
  XsLineCode: array[TCsLineStyle] of Byte = (0, 1, 2, 5, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13);
  XsUlCode: array[TCsUnderline] of Byte = (0, 1, 2, $21, $22);
  XsStdLink: array[0..15] of Byte = ($D0, $C9, $EA, $79, $F9, $BA, $CE, $11, $8C, $82, $00, $AA, $00, $4B, $A9, $0B);
  XsUrlMon: array[0..15] of Byte = ($E0, $C9, $EA, $79, $F9, $BA, $CE, $11, $8C, $82, $00, $AA, $00, $4B, $A9, $0B);
  XsFileMon: array[0..15] of Byte = ($03, $03, $00, $00, $00, $00, $00, $00, $C0, $00, $00, $00, $00, $00, $00, $46);

function XsBytes(const A: array of Byte): RawByteString;
var
  I: Integer;
begin
  SetLength(Result, Length(A));
  for I := 0 to High(A) do Result[I + 1] := AnsiChar(A[I]);
end;

{ OfficeArt（図）のレコード }
function XsEsc(AVerInst, AType: Word; const ABody: RawByteString): RawByteString;
begin
  Result := XsW(AVerInst) + XsW(AType) + XsD(Length(ABody)) + ABody;
end;

function XsEscHdr(AVerInst, AType: Word; ALen: Cardinal): RawByteString;
begin
  Result := XsW(AVerInst) + XsW(AType) + XsD(ALen);
end;

type
  EXsFormula = class(Exception);
  TXsMode = (xmCell, xmName, xmRel);
  TXsName = record
    Name, Def: string;
    Scope: Integer;             // -1 ブック全体・0 から シートの順
    Hidden, Undef: Boolean;
  end;
  TXsStrMap = specialize TDictionary<string, Integer>;

  TXsWriter = class
  public
    Book: TCsWorkbook;
    Sheets: TCsSheetList;
    Report: TCsXlsxReport;
    Pal: TXsPalette;
    DefFont: string;
    DefSize: Double;
    Fonts: TStringList;              // 内容 → 番号（Objects）
    FontRecs: array of RawByteString;
    Fmts: TStringList;               // 書式コード → 番号（Objects）
    XfMap: TXsStrMap;                // CsStyleKey → XF の番号
    XfRecs: array of RawByteString;  // 16 番から
    DefKey: string;
    Sst: TXsStrMap;
    SstList: array of string;
    SstRuns: array of RawByteString;  // 段階 F9：リッチテキストの並び（rgRun。ich・ifnt の 4 バイトずつ）
    SstTotal: Integer;
    Names: array of TXsName;
    ExtNames: TStringList;
    CurSheet: Integer;
    Mode: TXsMode;
    BaseC, BaseR: Integer;
    FOut, FExtra: RawByteString;
    { 図（コメント） }
    NextCluster, DgCount, ShapeCount, SpidMax: Integer;
    Clusters: array of record Dg, Used: Integer; end;
    constructor Create(ABook: TCsWorkbook; const ASheets: TCsSheetList; const ADefFont: string; ADefSize: Double;
      AReport: TCsXlsxReport);
    destructor Destroy; override;
    procedure Rep(ASheet: Integer; const AItem: string; ACount: Integer);
    function FontIndex(const S: TCsStyle): Integer;
    function FmtIndex(const ACode: string): Integer;
    function ColorIdx(AColor: TCsColor; ADefault: Integer): Integer;
    function XfIndex(const S: TCsStyle): Integer;
    function SstIndex(const S: string; const ARuns: RawByteString = ''): Integer;
    function RichRuns(const AText: string; const ARuns: TCsRichRuns; const ACell: TCsStyle): RawByteString;
    function SheetXti(const AName: string): Integer;
    function NameIndex(const AName: string): Integer;
    function ExtIndex(const AName: string): Integer;
    procedure Fail;
    procedure Emit(N: TCsfNode; ACtx: Byte; AArg: Boolean);
    procedure EmitRef(N: TCsfNode; ACls: Byte);
    procedure EmitCall(N: TCsfNode; const AName: string; ACtx: Byte; AArg: Boolean; AFirst: Integer);
    function Compile(const AText: string; AMode: TXsMode; ACol, ARow: Integer; AArray: Boolean; out ARgce: RawByteString): Boolean;
    function Dxfn(const P: TCsStylePatch): RawByteString;
    function SheetStream(AIdx: Integer; AActive: Boolean): RawByteString;
    function Globals(AActive: Integer; out ABoundPos: TCsIntArray): TXsBuf;
  end;

{ ---------- 段階 F9：保護（PROTECT・PASSWORD と、許すことは FEATHEADR の EnhancedProtection） ---------- }

const
  { EnhancedProtection のビット（立っていれば許す）。TCsProtectOption の順 }
  XsProtBits: array[TCsProtectOption] of Integer = (10, 14, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12);

function XsHashWord(const AHash: string): Integer;
begin
  Result := StrToIntDef('$' + AHash, 0) and $FFFF;
  if AHash = '' then Result := 0;
end;

function XsProtFlags(AAllow: TCsProtectOptions): Cardinal;
var
  Po: TCsProtectOption;
begin
  Result := 0;
  for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
    if Po in AAllow then Result := Result or (Cardinal(1) shl XsProtBits[Po]);
end;

constructor TXsWriter.Create(ABook: TCsWorkbook; const ASheets: TCsSheetList; const ADefFont: string; ADefSize: Double;
  AReport: TCsXlsxReport);
var
  I, Sc: Integer;
  Nm, Df: string;
begin
  inherited Create;
  Book := ABook;
  Sheets := ASheets;
  Report := AReport;
  Pal := TXsPalette.Create;
  DefFont := ADefFont;
  if DefFont = '' then DefFont := 'Calibri';
  DefSize := ADefSize;
  if DefSize <= 0 then DefSize := 11;
  Fonts := TStringList.Create;
  Fonts.CaseSensitive := True;
  Fmts := TStringList.Create;
  Fmts.CaseSensitive := True;
  XfMap := TXsStrMap.Create;
  Sst := TXsStrMap.Create;
  ExtNames := TStringList.Create;
  ExtNames.CaseSensitive := False;
  DefKey := CsStyleKey(CsDefaultStyle);
  NextCluster := 1;
  { 0〜3 番は、標準のフォント（4 番は使わない） }
  FontIndex(CsDefaultStyle);
  for I := 1 to 3 do
  begin
    SetLength(FontRecs, Length(FontRecs) + 1);
    FontRecs[High(FontRecs)] := FontRecs[0];
    Fonts.AddObject(#1 + IntToStr(I), TObject(PtrInt(I)));
  end;
  { 名前の定義 }
  if Book <> nil then
    for I := 0 to Book.Engine.NameCount - 1 do
    begin
      CsNameAt(Book, Sheets, I, Nm, Sc, Df);
      if Sc = -2 then Continue;
      SetLength(Names, Length(Names) + 1);
      Names[High(Names)].Name := Nm;
      Names[High(Names)].Def := Df;
      Names[High(Names)].Scope := Sc;
      Names[High(Names)].Hidden := CsNameHidden(Book, I);
      Names[High(Names)].Undef := False;
    end;
end;

destructor TXsWriter.Destroy;
begin
  Pal.Free;
  Fonts.Free;
  Fmts.Free;
  XfMap.Free;
  Sst.Free;
  ExtNames.Free;
  inherited Destroy;
end;

procedure TXsWriter.Rep(ASheet: Integer; const AItem: string; ACount: Integer);
var
  Nm: string;
begin
  if (Report = nil) or (ACount <= 0) then Exit;
  if (ASheet >= 0) and (ASheet <= High(Sheets)) then Nm := Sheets[ASheet].Name else Nm := '';
  Report.Add(Nm, AItem, ACount);
end;

function TXsWriter.ColorIdx(AColor: TCsColor; ADefault: Integer): Integer;
begin
  Result := Pal.Index(AColor);
  if Result < 0 then Result := ADefault;
end;

function TXsWriter.FontIndex(const S: TCsStyle): Integer;
var
  Nm, Key: string;
  Sz: Double;
  Tw, Icv, I: Integer;
  Body: RawByteString;
begin
  Nm := S.FontName;
  if Nm = '' then Nm := DefFont;
  Sz := S.FontSize;
  if Sz <= 0 then Sz := DefSize;
  Tw := EnsureRange(Round(Sz * 20), 20, 8191);
  if S.FontColor = CsClDefault then Icv := $7FFF else Icv := ColorIdx(S.FontColor, $7FFF);
  Key := Nm + '|' + IntToStr(Tw) + '|' + IntToStr(Ord(S.Bold)) + IntToStr(Ord(S.Italic)) + IntToStr(Ord(S.Strike)) +
    IntToStr(Ord(S.Underline)) + IntToStr(Ord(S.FontScript)) + '|' + IntToStr(Icv);
  I := Fonts.IndexOf(Key);
  if I >= 0 then Exit(Integer(PtrInt(Fonts.Objects[I])));
  if UTF8Length(Nm) > 255 then Nm := UTF8Copy(Nm, 1, 255);
  Body := XsW(Tw) + XsW(Ord(S.Italic) * 2 + Ord(S.Strike) * 8) + XsW(Icv) + XsW(400 + Ord(S.Bold) * 300) +
    XsW(Ord(S.FontScript)) + AnsiChar(XsUlCode[S.Underline]) + #0#1#0 + XsStr8(Nm);
  SetLength(FontRecs, Length(FontRecs) + 1);
  FontRecs[High(FontRecs)] := Body;
  Result := High(FontRecs);
  if Result >= 4 then Inc(Result);
  Fonts.AddObject(Key, TObject(PtrInt(Result)));
end;

function TXsWriter.FmtIndex(const ACode: string): Integer;
var
  I: Integer;
begin
  if (ACode = '') or SameText(ACode, 'General') then Exit(0);
  if ACode = '@' then Exit(49);
  I := Fmts.IndexOf(ACode);
  if I >= 0 then Exit(Integer(PtrInt(Fmts.Objects[I])));
  Result := 164 + Fmts.Count;
  Fmts.AddObject(ACode, TObject(PtrInt(Result)));
end;

function TXsWriter.XfIndex(const S: TCsStyle): Integer;
var
  Key: string;
  Ifnt, Ifmt, I: Integer;
  B1, B2, Cl, Fls, Fore, Back, DgD, IcD: Cardinal;
  Ind: Byte;

  function Side(ASide: Integer): Cardinal;
  begin
    Result := XsLineCode[S.Borders[ASide].Style];
  end;

  function SideIcv(ASide: Integer): Cardinal;
  begin
    if S.Borders[ASide].Style = lsNone then Result := 0
    else Result := ColorIdx(S.Borders[ASide].Color, 64);
  end;

begin
  Key := CsStyleKey(S);
  if Key = DefKey then Exit(15);
  if XfMap.TryGetValue(Key, Result) then Exit;
  Ifnt := FontIndex(S);
  Ifmt := FmtIndex(S.NumFormat);
  B1 := Side(0) or (Side(2) shl 4) or (Side(1) shl 8) or (Side(3) shl 12) or (SideIcv(0) shl 16) or (SideIcv(2) shl 23);
  DgD := 0;
  IcD := 0;
  if (S.Diagonal.Style <> lsNone) and (S.DiagUp or S.DiagDown) then
  begin
    DgD := XsLineCode[S.Diagonal.Style];
    IcD := ColorIdx(S.Diagonal.Color, 64);
    if S.DiagDown then B1 := B1 or $40000000;
    if S.DiagUp then B1 := B1 or $80000000;
  end;
  if S.FillColor = CsClNone then
  begin
    Fls := 0; Fore := 64; Back := 65;
  end
  else if S.FillPattern = fpSolid then
  begin
    Fls := 1; Fore := ColorIdx(S.FillColor, 64); Back := 64;
  end
  else
  begin
    Fls := Ord(S.FillPattern) + 1; Fore := ColorIdx(S.FillColor, 64);
    if S.FillBack = CsClNone then Back := 65 else Back := ColorIdx(S.FillBack, 65);
  end;
  B2 := SideIcv(1) or (SideIcv(3) shl 7) or (IcD shl 14) or (DgD shl 21) or (Fls shl 26);
  Cl := Fore or (Back shl 7);
  Ind := Min(15, Max(0, S.Indent)) or (Ord(S.ShrinkToFit) shl 4) or ((S.ReadingOrder and 3) shl 6);
  SetLength(XfRecs, Length(XfRecs) + 1);
  XfRecs[High(XfRecs)] := XsW(Ifnt) + XsW(Ifmt) + XsW(Ord(not S.Unlocked) or (Ord(S.FormulaHidden) shl 1)) +
    AnsiChar(Ord(S.HAlign) or (Ord(S.Wrap) shl 3) or (Ord(S.VAlign) shl 4)) + AnsiChar(EnsureRange(S.Rotation, 0, 255)) +
    AnsiChar(Ind) + #$FC + XsD(B1) + XsD(B2) + XsW(Cl);
  I := 16 + High(XfRecs);
  XfMap.Add(Key, I);
  Result := I;
end;

function StrToHexS(const S: RawByteString): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do Result := Result + IntToHex(Ord(S[I]), 2);
end;

function TXsWriter.SstIndex(const S: string; const ARuns: RawByteString): Integer;
var
  Key: string;
begin
  Inc(SstTotal);
  Key := S;
  if ARuns <> '' then Key := S + #0 + StrToHexS(ARuns);
  if Sst.TryGetValue(Key, Result) then Exit;
  Result := Length(SstList);
  SetLength(SstList, Result + 1);
  SetLength(SstRuns, Result + 1);
  SstList[Result] := S;
  SstRuns[Result] := ARuns;
  Sst.Add(Key, Result);
end;

{ 段階 F9：リッチテキストの並び → rgRun（位置は UTF-16 の単位。フォントは、並びの書式） }
function TXsWriter.RichRuns(const AText: string; const ARuns: TCsRichRuns; const ACell: TCsStyle): RawByteString;
var
  I, Cp, U16: Integer;
  J: Integer;
  Ch: Byte;
begin
  Result := '';
  Cp := 0;
  U16 := 0;
  J := 1;
  for I := 0 to High(ARuns) do
  begin
    { ARuns[I].Start（コードポイント）まで進めて、UTF-16 の位置を数える }
    while (Cp < ARuns[I].Start) and (J <= Length(AText)) do
    begin
      Ch := Ord(AText[J]);
      if Ch >= $F0 then Inc(U16, 2) else Inc(U16);
      Inc(J);
      while (J <= Length(AText)) and ((Ord(AText[J]) and $C0) = $80) do Inc(J);
      Inc(Cp);
    end;
    Result := Result + XsW(U16) + XsW(FontIndex(CsRichRunStyle(ACell, ARuns[I])));
  end;
end;

{ シートの XTI の番号（シートの順と同じ）。ないシートは -1 }
function TXsWriter.SheetXti(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Sheets) do
    if UTF8CompareText(Sheets[I].Name, AName) = 0 then Exit(I);
  Result := -1;
end;

{ 名前の番号（1 から）。いまのシートの名前・ブックの名前の順に探す。なければ、定義のない名前を足す }
function TXsWriter.NameIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Names) do
    if (Names[I].Scope = CurSheet) and (CurSheet >= 0) and (UTF8CompareText(Names[I].Name, AName) = 0) then Exit(I + 1);
  for I := 0 to High(Names) do
    if (Names[I].Scope = -1) and (UTF8CompareText(Names[I].Name, AName) = 0) then Exit(I + 1);
  SetLength(Names, Length(Names) + 1);
  with Names[High(Names)] do
  begin
    Name := AName;
    Def := '';
    Scope := -1;
    Hidden := True;
    Undef := True;
  end;
  Result := Length(Names);
end;

function TXsWriter.ExtIndex(const AName: string): Integer;
begin
  Result := ExtNames.IndexOf(AName);
  if Result < 0 then Result := ExtNames.Add(AName);
  Inc(Result);
end;

procedure TXsWriter.Fail;
begin
  raise EXsFormula.Create('xls');
end;

{ 参照（セル・範囲・列・行） }
procedure TXsWriter.EmitRef(N: TCsfNode; ACls: Byte);
var
  C1, R1, C2, R2, X: Integer;
  Ac1, Ar1, Ac2, Ar2, Area: Boolean;

  function Rw(R: Integer; AAbs: Boolean): RawByteString;
  begin
    if (Mode = xmRel) and not AAbs and not N.HasSheet then Result := XsW(Word((R - BaseR) and $FFFF))
    else Result := XsW(R);
  end;

  function Cw(C: Integer; AC, AR: Boolean): RawByteString;
  var
    V: Word;
  begin
    if (Mode = xmRel) and not AC and not N.HasSheet then V := (C - BaseC) and $FF else V := C;
    if not AC then V := V or $4000;
    if not AR then V := V or $8000;
    Result := XsW(V);
  end;

begin
  Area := True;
  case N.Kind of
    nkCell:
      begin
        C1 := N.C1; R1 := N.R1; C2 := C1; R2 := R1;
        Ac1 := N.AC1; Ar1 := N.AR1; Ac2 := Ac1; Ar2 := Ar1;
        Area := False;
      end;
    nkRange:
      begin
        C1 := N.C1; R1 := N.R1; C2 := N.C2; R2 := N.R2;
        Ac1 := N.AC1; Ar1 := N.AR1; Ac2 := N.AC2; Ar2 := N.AR2;
      end;
    nkCols:
      begin
        C1 := N.C1; C2 := N.C2; R1 := 0; R2 := XsMaxRows - 1;
        Ac1 := N.AC1; Ac2 := N.AC2; Ar1 := True; Ar2 := True;
      end;
  else
    begin
      R1 := N.R1; R2 := N.R2; C1 := 0; C2 := XsMaxCols - 1;
      Ar1 := N.AR1; Ar2 := N.AR2; Ac1 := True; Ac2 := True;
    end;
  end;
  if (C1 < 0) or (R1 < 0) or (C2 >= XsMaxCols) or (R2 >= XsMaxRows) then Fail;
  if N.HasSheet then
  begin
    X := SheetXti(N.Sheet);
    if X < 0 then
    begin
      FOut := FOut + #$1C#$17;               // ないシート：#REF!
      Exit;
    end;
    if Area then FOut := FOut + AnsiChar($1B + ACls) + XsW(X) + XsW(R1) + XsW(R2) + Cw(C1, Ac1, Ar1) + Cw(C2, Ac2, Ar2)
    else FOut := FOut + AnsiChar($1A + ACls) + XsW(X) + XsW(R1) + Cw(C1, Ac1, Ar1);
    Exit;
  end;
  if Mode = xmRel then
  begin
    if Area then FOut := FOut + AnsiChar($0D + ACls) + Rw(R1, Ar1) + Rw(R2, Ar2) + Cw(C1, Ac1, Ar1) + Cw(C2, Ac2, Ar2)
    else FOut := FOut + AnsiChar($0C + ACls) + Rw(R1, Ar1) + Cw(C1, Ac1, Ar1);
  end
  else if Area then FOut := FOut + AnsiChar($05 + ACls) + XsW(R1) + XsW(R2) + Cw(C1, Ac1, Ar1) + Cw(C2, Ac2, Ar2)
  else FOut := FOut + AnsiChar($04 + ACls) + XsW(R1) + Cw(C1, Ac1, Ar1);
end;

{ 関数の呼び出し。AFirst：N.Kids の、何番目からが引数か（nkIntersect・nkSpillRef は、名前で呼ぶ） }
procedure TXsWriter.EmitCall(N: TCsfNode; const AName: string; ACtx: Byte; AArg: Boolean; AFirst: Integer);
var
  Id, Mn, Mx, I, Argc: Integer;
  Cls, KidCtx: Byte;
  Nm: string;
  Builtin: Boolean;
begin
  Argc := Length(N.Kids) - AFirst;
  Builtin := XsFuncOf(AName, Id, Mn, Mx);
  if Builtin and ((Argc < Mn) or (Argc > Mx)) then Fail;
  if Argc > 254 then Fail;
  KidCtx := ACtx;
  if XsInList(XsArrFuncs, AName) then KidCtx := $60;
  if ACtx = $60 then Cls := $60
  else if AArg and XsInList(XsRefFuncs, AName) then Cls := $20
  else Cls := $40;
  if not Builtin then
  begin
    if XsInList(XsAtpText, AName) then Nm := AName
    else if (AName = 'SORT') or (AName = 'FILTER') then Nm := '_xlfn._xlws.' + AName
    else Nm := '_xlfn.' + AName;
    FOut := FOut + #$39 + XsW(Length(Sheets)) + XsW(ExtIndex(Nm)) + XsW(0);
  end;
  for I := AFirst to High(N.Kids) do Emit(N.Kids[I], KidCtx, True);
  if not Builtin then FOut := FOut + AnsiChar($02 + Cls) + AnsiChar(Argc + 1) + XsW($00FF)
  else if (Mn = Mx) and (Argc = Mn) then FOut := FOut + AnsiChar($01 + Cls) + XsW(Id)
  else FOut := FOut + AnsiChar($02 + Cls) + AnsiChar(Argc) + XsW(Id);
end;

procedure TXsWriter.Emit(N: TCsfNode; ACtx: Byte; AArg: Boolean);
var
  Cls, B: Byte;
  I: Integer;
  K: TCsfNode;
  U: UnicodeString;
begin
  if ACtx = $60 then Cls := $60 else if AArg then Cls := $20 else Cls := $40;
  case N.Kind of
    nkNum:
      if (Frac(N.Num) = 0) and (N.Num >= 0) and (N.Num <= 65535) then
        FOut := FOut + #$1E + XsW(Round(N.Num))
      else FOut := FOut + #$1F + XsF(N.Num);
    nkStr:
      begin
        U := XsU16(N.Text);
        if Length(U) > 255 then Fail;
        FOut := FOut + #$17 + XsStr8(N.Text);
      end;
    nkBool: FOut := FOut + #$1D + AnsiChar(Ord(N.Bool));
    nkErr: FOut := FOut + #$1C + AnsiChar(XsErrCode(CsfErrorText(N.Err)));
    nkCell, nkRange, nkCols, nkRows: EmitRef(N, Cls);
    nkName: FOut := FOut + AnsiChar($03 + Cls) + XsD(NameIndex(N.Orig));
    nkNeg, nkPos, nkPct:
      begin
        Emit(N.Kids[0], ACtx, False);
        case N.Kind of
          nkNeg: FOut := FOut + #$13;
          nkPos: FOut := FOut + #$12;
        else
          FOut := FOut + #$14;
        end;
      end;
    nkParen:
      begin
        Emit(N.Kids[0], ACtx, AArg);
        FOut := FOut + #$15;
      end;
    nkBin:
      begin
        Emit(N.Kids[0], ACtx, False);
        Emit(N.Kids[1], ACtx, False);
        case N.Text of
          '+': B := $03;
          '-': B := $04;
          '*': B := $05;
          '/': B := $06;
          '^': B := $07;
          '&': B := $08;
          '<': B := $09;
          '<=': B := $0A;
          '=': B := $0B;
          '>=': B := $0C;
          '>': B := $0D;
          '<>': B := $0E;
        else
          begin
            Fail;
            B := 0;
          end;
        end;
        FOut := FOut + AnsiChar(B);
      end;
    nkCall:
      begin
        if Copy(N.Text, 1, 6) = '_XLFN.' then Fail;
        EmitCall(N, N.Text, ACtx, AArg, 0);
      end;
    nkEmpty: FOut := FOut + #$16;
    nkArray:
      begin
        if (N.C1 < 1) or (N.R1 < 1) or (N.C1 > 256) then Fail;
        FOut := FOut + #$60 + XsZ(7);
        FExtra := FExtra + AnsiChar(N.C1 - 1) + XsW(N.R1 - 1);
        for I := 0 to High(N.Kids) do
        begin
          K := N.Kids[I];
          case K.Kind of
            nkNum: FExtra := FExtra + #1 + XsF(K.Num);
            nkStr: FExtra := FExtra + #2 + XsStr16(K.Text);
            nkBool: FExtra := FExtra + #4 + AnsiChar(Ord(K.Bool)) + XsZ(7);
            nkErr: FExtra := FExtra + #$10 + AnsiChar(XsErrCode(CsfErrorText(K.Err))) + XsZ(7);
          else
            FExtra := FExtra + #0 + XsZ(8);
          end;
        end;
      end;
    nkIntersect: EmitCall(N, 'SINGLE', ACtx, AArg, 0);
    nkSpillRef: EmitCall(N, 'ANCHORARRAY', ACtx, AArg, 0);
  else
    Fail;                                    // nkInvoke（LAMBDA を呼ぶ）
  end;
end;

{ 式の文字（= で始まる）→ トークンの並び（配列のデータ rgcb を後ろに付けたもの）。書けなければ False }
function TXsWriter.Compile(const AText: string; AMode: TXsMode; ACol, ARow: Integer; AArray: Boolean;
  out ARgce: RawByteString): Boolean;
var
  N: TCsfNode;
  E: TCsfParseError;
begin
  Result := False;
  ARgce := '';
  if not CsfParse(AText, N, E) then Exit;
  try
    Mode := AMode;
    BaseC := ACol;
    BaseR := ARow;
    FOut := '';
    FExtra := '';
    try
      if AArray then Emit(N, $60, False)
      else if AMode = xmName then Emit(N, $40, True)
      else Emit(N, $40, False);
      if Length(FOut) > 1800 then Exit;
      ARgce := XsW(Length(FOut)) + FOut + FExtra;
      Result := True;
    except
      on EXsFormula do Result := False;
    end;
  finally
    N.Free;
  end;
end;

{ 条件付き書式の書式（DXFN：文字と塗りつぶし） }
function TXsWriter.Dxfn(const P: TCsStylePatch): RawByteString;
var
  Fl, Ts, TsN, Icv: Cardinal;
  F: TCsStyleFields;
  Fnt, Pat: RawByteString;
begin
  F := P.Fields;
  Fl := $003FFFFF;
  Fnt := '';
  Pat := '';
  if F * [spFontColor, spBold, spItalic, spUnderline, spStrike] <> [] then
  begin
    Fl := Fl or $04000000;
    Ts := 0;
    TsN := $82;
    if spItalic in F then begin TsN := TsN and not Cardinal(2); if P.Style.Italic then Ts := Ts or 2; end;
    if spStrike in F then begin TsN := TsN and not Cardinal($80); if P.Style.Strike then Ts := Ts or $80; end;
    Icv := $FFFFFFFF;
    if spFontColor in F then
    begin
      if P.Style.FontColor = CsClDefault then Icv := $7FFF else Icv := ColorIdx(P.Style.FontColor, $7FFF);
    end;
    Fnt := XsZ(64) + XsD($FFFFFFFF) + XsD(Ts) + XsW(400 + 300 * Ord((spBold in F) and P.Style.Bold)) + XsW(0) +
      AnsiChar(XsUlCode[P.Style.Underline]) + #0 + XsW(0) + XsD(Icv) + XsD(0) + XsD(TsN) + XsD(1) +
      XsD(Ord(not (spUnderline in F))) + XsD(Ord(not (spBold in F))) + XsD(0) + XsD($FFFFFFFF) + XsD($FFFFFFFF) + XsW(1);
  end;
  if spFill in F then
  begin
    Fl := (Fl and not Cardinal($00050000)) or $20000000;
    if P.Style.FillColor = CsClNone then Pat := XsW(0) + XsW(64 or (64 shl 7))
    else Pat := XsW(1 shl 10) + XsW(64 or (ColorIdx(P.Style.FillColor, 64) shl 7));
  end;
  Result := XsD(Fl) + XsW(0) + Fnt + Pat;
end;

{ 値の 8 バイト（式の結果） }
function XsResult(AKind: TCsKind; ANum: Double; const AText: string): RawByteString;
begin
  case AKind of
    ckNumber: Result := XsF(ANum);
    ckText:
      if AText = '' then Result := #3#0#0#0#0#0#$FF#$FF
      else Result := #0#0#0#0#0#0#$FF#$FF;
    ckBool: Result := #1#0 + AnsiChar(Ord(ANum <> 0)) + #0#0#0#$FF#$FF;
    ckError: Result := #2#0 + AnsiChar(XsErrCode(AText)) + #0#0#0#$FF#$FF;
  else
    Result := XsF(0);
  end;
end;

function TXsWriter.SheetStream(AIdx: Integer; AActive: Boolean): RawByteString;
type
  TXsNote = record
    C, R: Integer;
    Text: string;
  end;
var
  D: TCsSheetData;
  B: TXsBuf;
  Keys: TCsInt64Array;
  RowList: TCsIntArray;
  RowSet: TCsIntMap;
  Notes: array of TXsNote;
  K: Int64;
  I, J, C, R, N, Kp, Blk, BlkEnd, MinR, MaxR, MinC, MaxC, Out_, BadF, CfDrop, LongT, Ht, Sid, Xf, Fl, SpR, SpC, Ac, Ar,
    Wd, C2, Base, Spid, Clus, Ct, Cp: Integer;
  SpF, IsArr, Hid: Boolean;
  X: TCsCell;
  Rg, Rg2, Body, Txt, Head: RawByteString;
  S, F1, F2, A, Tx: string;
  Rule: TCsCondRule;
  Rng: TCsRange;
  Gd: TGUID;
  U: UnicodeString;

  function InSheet(ACol, ARow: Integer): Boolean;
  begin
    Result := (ACol >= 0) and (ACol < XsMaxCols) and (ARow >= 0) and (ARow < XsMaxRows);
  end;

  function ColSig(ACol: Integer): string;
  var
    W_, S_: Integer;
  begin
    if not D.ColW.TryGetValue(ACol, W_) then W_ := D.DefW;
    if not D.ColStyle.TryGetValue(ACol, S_) then S_ := D.SheetStyle;
    Result := IntToStr(W_) + '|' + IntToStr(Ord(D.HidCols.ContainsKey(ACol))) + '|' + IntToStr(S_) + '|' +
      IntToStr(Ord(D.ColW.ContainsKey(ACol)));
  end;

  function NeedCol(ACol: Integer): Boolean;
  begin
    Result := D.ColW.ContainsKey(ACol) or D.HidCols.ContainsKey(ACol) or D.ColStyle.ContainsKey(ACol) or (D.SheetStyle <> 0);
  end;

  procedure ColInfo(AFirst, ALast: Integer);
  var
    W_, S_: Integer;
  begin
    if not D.ColW.TryGetValue(AFirst, W_) then W_ := D.DefW;
    if not D.ColStyle.TryGetValue(AFirst, S_) then S_ := D.SheetStyle;
    B.Rec($007D, XsW(AFirst) + XsW(ALast) + XsW(EnsureRange(Round(W_ / 7 * 256), 0, 65535)) +
      XsW(XfIndex(D.Styles[S_])) + XsW(Ord(D.HidCols.ContainsKey(AFirst)) or (Ord(D.ColW.ContainsKey(AFirst)) shl 1)) + XsW(0));
  end;

  procedure ValueCell(ACol, ARow, AXf: Integer; AKind: TCsKind; ANum: Double; const AText: string; ARich: Boolean = False;
    AStyle: Integer = 0);
  var
    T: string;
    Rs: RawByteString;
    Rr: TCsRichRuns;
  begin
    case AKind of
      ckNumber: B.Rec($0203, XsW(ARow) + XsW(ACol) + XsW(AXf) + XsF(ANum));
      ckText:
        begin
          T := AText;
          if (T <> '') and (T[1] = '''') then Delete(T, 1, 1);
          Rs := '';
          if Length(XsU16(T)) > 32767 then
          begin
            Inc(LongT);
            T := UTF8Encode(Copy(XsU16(T), 1, 32767));
          end
          else if ARich then
          begin
            Rr := D.RichAt(ACol, ARow);                          // 段階 F9：リッチテキスト
            if Length(Rr) > 0 then Rs := RichRuns(T, Rr, D.Styles[AStyle]);
          end;
          B.Rec($00FD, XsW(ARow) + XsW(ACol) + XsW(AXf) + XsD(SstIndex(T, Rs)));
        end;
      ckBool: B.Rec($0205, XsW(ARow) + XsW(ACol) + XsW(AXf) + AnsiChar(Ord(ANum <> 0)) + #0);
      ckError: B.Rec($0205, XsW(ARow) + XsW(ACol) + XsW(AXf) + AnsiChar(XsErrCode(AText)) + #1);
    else
      B.Rec($0201, XsW(ARow) + XsW(ACol) + XsW(AXf));
    end;
  end;

  procedure StringRec(const AText: string);
  var
    W_: UnicodeString;
  begin
    W_ := XsU16(AText);
    if Length(W_) > 32767 then SetLength(W_, 32767);
    B.CharsRecs($0207, XsW(Length(W_)), W_);
  end;

  procedure WriteCell(ACol, ARow: Integer; const ACell: TCsCell);
  var
    Rgce: RawByteString;
    VK: TCsKind;
    VT: string;
  begin
    Xf := XfIndex(D.Styles[ACell.Style]);
    { こぼれ出しの子：アンカーの配列の式を指す }
    if ACell.SpillOf and D.SpillAnchor(ACol, ARow, Ac, Ar) and InSheet(Ac, Ar) and (ACell.Kind in [ckNumber, ckText, ckBool, ckError]) then
    begin
      VT := ACell.Raw;
      if (ACell.Kind = ckText) and (VT <> '') and (VT[1] = '''') then Delete(VT, 1, 1);
      B.Rec($0006, XsW(ARow) + XsW(ACol) + XsW(Xf) + XsResult(ACell.Kind, ACell.Num, VT) + XsW(0) + XsD(0) + XsW(5) + #$01 +
        XsW(Ar) + XsW(Ac));
      if (ACell.Kind = ckText) and (VT <> '') then StringRec(VT);
      Exit;
    end;
    if ACell.Kind <> ckFormula then
    begin
      ValueCell(ACol, ARow, Xf, ACell.Kind, ACell.Num, ACell.Raw, ACell.Rich <> '', ACell.Style);
      Exit;
    end;
    SpR := 1;
    SpC := 1;
    SpF := False;
    D.SpillInfo(ACol, ARow, SpR, SpC, SpF);
    IsArr := (SpR * SpC > 1) or SpF or ((ACell.CKind = ckError) and (ACell.CText = '#SPILL!')) or XlNeedsDynamic(ACell.Raw);
    VK := ACell.CKind;
    VT := ACell.CText;
    if not Compile(ACell.Raw, xmCell, ACol, ARow, IsArr, Rgce) then
    begin
      Inc(BadF);
      if VK = ckEmpty then ValueCell(ACol, ARow, Xf, ckEmpty, 0, '')
      else if VK = ckError then ValueCell(ACol, ARow, Xf, ckError, 0, VT)
      else ValueCell(ACol, ARow, Xf, VK, ACell.Num, VT);
      Exit;
    end;
    if IsArr then
    begin
      B.Rec($0006, XsW(ARow) + XsW(ACol) + XsW(Xf) + XsResult(VK, ACell.Num, VT) + XsW(0) + XsD(0) + XsW(5) + #$01 + XsW(ARow) + XsW(ACol));
      B.Rec($0221, XsW(ARow) + XsW(Min(XsMaxRows - 1, ARow + Max(1, SpR) - 1)) + AnsiChar(ACol) +
        AnsiChar(Min(XsMaxCols - 1, ACol + Max(1, SpC) - 1)) + XsW(0) + XsD(0) + Rgce);
    end
    else
      B.Rec($0006, XsW(ARow) + XsW(ACol) + XsW(Xf) + XsResult(VK, ACell.Num, VT) + XsW(0) + XsD(0) + Rgce);
    if (VK = ckText) and (VT <> '') then StringRec(VT);
  end;

  function Ref8(const ARg: TCsRange): RawByteString;
  begin
    Result := XsW(ARg.Row1) + XsW(ARg.Row2) + XsW(ARg.Col1) + XsW(ARg.Col2);
  end;

begin
  D := Sheets[AIdx];
  CurSheet := AIdx;
  B := TXsBuf.Create;
  RowSet := TCsIntMap.Create;
  try
    Out_ := 0; BadF := 0; CfDrop := 0; LongT := 0;
    { セル（行の順・行の中は列の順） }
    Keys := D.Cells.Keys;
    N := 0;
    MinR := MaxInt; MaxR := -1; MinC := MaxInt; MaxC := -1;
    for I := 0 to High(Keys) do
    begin
      R := Integer(Keys[I] div CsMaxCols);
      C := Integer(Keys[I] mod CsMaxCols);
      if not InSheet(C, R) then begin Inc(Out_); Continue; end;
      Keys[N] := Keys[I];
      Inc(N);
      RowSet.AddOrSetValue(R, 1);
      MinR := Min(MinR, R); MaxR := Max(MaxR, R); MinC := Min(MinC, C); MaxC := Max(MaxC, C);
    end;
    SetLength(Keys, N);
    for R in D.RowH.Keys do if R < XsMaxRows then RowSet.AddOrSetValue(R, 1);
    for R in D.HidRows.Keys do if R < XsMaxRows then RowSet.AddOrSetValue(R, 1);
    for R in D.RowStyle.Keys do if R < XsMaxRows then RowSet.AddOrSetValue(R, 1);
    SetLength(RowList, RowSet.Count);
    I := 0;
    for R in RowSet.Keys do begin RowList[I] := R; Inc(I); end;
    if Length(RowList) > 1 then specialize TArrayHelper<Integer>.Sort(RowList);
    { 見出し・列 }
    B.Rec($0809, XsW($0600) + XsW($0010) + XsW($0DBB) + XsW($07CC) + XsD($000100C1) + XsD($00000106));
    B.Rec($0225, XsW(1) + XsW(EnsureRange(D.DefH * 15, 1, $7FFF)));
    B.Rec($0081, XsW($04C1));
    { 段階 F9：シートの保護（PROTECT・SCENPROTECT・OBJPROTECT・PASSWORD。DEFCOLWIDTH の前） }
    if D.SheetProtected then
    begin
      B.Rec($0012, XsW(1));
      B.Rec($00DD, XsW(1));
      B.Rec($0063, XsW(1));
      B.Rec($0013, XsW(XsHashWord(D.ProtectHash)));
    end;
    B.Rec($0055, XsW(Max(0, Round((D.DefW - 5) / 7))));
    B.Rec($0099, XsW(EnsureRange(Round(D.DefW / 7 * 256), 0, 65535)));
    C := 0;
    while C < XsMaxCols do
    begin
      if not NeedCol(C) then begin Inc(C); Continue; end;
      C2 := C;
      S := ColSig(C);
      while (C2 + 1 < XsMaxCols) and NeedCol(C2 + 1) and (ColSig(C2 + 1) = S) do Inc(C2);
      ColInfo(C, C2);
      C := C2 + 1;
    end;
    if MaxR < 0 then B.Rec($0200, XsD(0) + XsD(0) + XsW(0) + XsW(0) + XsW(0))
    else B.Rec($0200, XsD(MinR) + XsD(MaxR + 1) + XsW(MinC) + XsW(MaxC + 1) + XsW(0));
    { 行とセル（32 行ずつ） }
    Kp := 0;
    I := 0;
    while I <= High(RowList) do
    begin
      Blk := RowList[I] div 32;
      BlkEnd := I;
      while (BlkEnd + 1 <= High(RowList)) and (RowList[BlkEnd + 1] div 32 = Blk) do Inc(BlkEnd);
      { ROW }
      J := Kp;
      for N := I to BlkEnd do
      begin
        R := RowList[N];
        MinC := -1; MaxC := -1;
        while (J <= High(Keys)) and (Keys[J] div CsMaxCols < R) do Inc(J);
        while (J <= High(Keys)) and (Keys[J] div CsMaxCols = R) do
        begin
          C := Integer(Keys[J] mod CsMaxCols);
          if MinC < 0 then MinC := C;
          MaxC := C;
          Inc(J);
        end;
        Fl := $100;
        if D.RowH.TryGetValue(R, Ht) then Fl := Fl or $40 else Ht := D.DefH;
        if D.HidRows.ContainsKey(R) then Fl := Fl or $20;
        if D.RowStyle.TryGetValue(R, Sid) then Fl := Fl or $80 or (XfIndex(D.Styles[Sid]) shl 16)
        else Fl := Fl or (15 shl 16);
        B.Rec($0208, XsW(R) + XsW(Max(0, MinC)) + XsW(MaxC + 1) + XsW(EnsureRange(Ht * 15, 0, $7FFF)) + XsW(0) + XsW(0) + XsD(Fl));
      end;
      { セル }
      while (Kp <= High(Keys)) and (Keys[Kp] div CsMaxCols <= RowList[BlkEnd]) do
      begin
        K := Keys[Kp];
        X := D.Cells[K];
        WriteCell(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), X);
        Inc(Kp);
      end;
      I := BlkEnd + 1;
    end;
    { コメント（図・OBJ・TXO。その後に NOTE） }
    SetLength(Notes, 0);
    for I := 0 to High(Keys) do
    begin
      X := D.Cells[Keys[I]];
      if X.Note = '' then Continue;
      SetLength(Notes, Length(Notes) + 1);
      Notes[High(Notes)].C := Integer(Keys[I] mod CsMaxCols);
      Notes[High(Notes)].R := Integer(Keys[I] div CsMaxCols);
      Notes[High(Notes)].Text := XsLf(X.Note);
    end;
    if Length(Notes) > 0 then
    begin
      Inc(DgCount);
      N := Length(Notes) + 1;                              // 図の数（グループを含む）
      Clus := (N + 1023) div 1024;
      Base := NextCluster * 1024;
      for I := 0 to Clus - 1 do
      begin
        SetLength(Clusters, Length(Clusters) + 1);
        Clusters[High(Clusters)].Dg := DgCount;
        Clusters[High(Clusters)].Used := Min(1024, N - I * 1024);
      end;
      Inc(NextCluster, Clus);
      Inc(ShapeCount, N);
      SpidMax := Max(SpidMax, Base + N);
      for I := 0 to High(Notes) do
      begin
        Spid := Base + 1 + I;
        C := Notes[I].C;
        R := Notes[I].R;
        Body := XsEsc($0CA2, $F00A, XsD(Spid) + XsD($0A00)) +
          XsEsc($00D3, $F00B, XsW($0080) + XsD(0) + XsW($008B) + XsD(2) + XsW($00BF) + XsD($00080008) + XsW($0158) + XsD(0) +
            XsW($0181) + XsD($00E1FFFF) + XsW($0183) + XsD($00E1FFFF) + XsW($0185) + XsD($100000F4) + XsW($01BF) + XsD($00100010) +
            XsW($01C3) + XsD($100000F4) + XsW($0201) + XsD(0) + XsW($0203) + XsD($100000F4) + XsW($023F) + XsD($00030003) +
            XsW($03BF) + XsD($00020002)) +
          XsEsc($0000, $F010, XsW(3) + XsW(Min(C + 1, XsMaxCols - 1)) + XsW(15) + XsW(Max(0, R - 1)) + XsW(10) +
            XsW(Min(C + 3, XsMaxCols - 1)) + XsW(15) + XsW(Min(R + 3, XsMaxRows - 1)) + XsW(16)) +
          XsEsc($0000, $F011, '');
        Body := XsEscHdr($000F, $F004, Length(Body) + 8) + Body;
        if I = 0 then
        begin
          Head := XsEsc($000F, $F004, XsEsc($0001, $F009, XsZ(16)) + XsEsc($0002, $F00A, XsD(Base) + XsD($0005)));
          J := Length(Head) + Length(Notes) * (Length(Body) + 8);       // 図のグループの中身
          Body := XsEscHdr($000F, $F002, 16 + 8 + J) + XsEsc(DgCount shl 4, $F008, XsD(N) + XsD(Base + N - 1)) +
            XsEscHdr($000F, $F003, J) + Head + Body;
        end;
        B.Rec($00EC, Body);
        CreateGUID(Gd);
        SetLength(Rg, 16);
        Move(Gd, Rg[1], 16);
        B.Rec($005D, XsW($15) + XsW($12) + XsW($19) + XsW(I + 1) + XsW($4011) + XsZ(12) + XsW($0D) + XsW($16) + Rg + XsW(0) + XsD(0) +
          XsW(0) + XsW(0));
        B.Rec($00EC, XsEsc($0000, $F00D, ''));
        U := XsU16(Notes[I].Text);
        if Length(U) > 32767 then SetLength(U, 32767);
        B.Rec($01B6, XsW($0212) + XsW(0) + XsW(0) + XsD(0) + XsW(Length(U)) + XsW(16) + XsD(0));
        if Length(U) > 0 then B.CharsRecs($003C, '', U);
        B.Rec($003C, XsW(0) + XsW(0) + XsD(0) + XsW(Length(U)) + XsW(0) + XsD(0));
      end;
      for I := 0 to High(Notes) do
        B.Rec($001C, XsW(Notes[I].R) + XsW(Notes[I].C) + XsW(0) + XsW(I + 1) + XsStr16('TCsheet') + #0);
    end;
    { 表示 }
    Fl := $00B4;                                          // 見出し・0 の表示・標準の色・アウトライン
    if D.ShowGridLines then Fl := Fl or $0002;
    if not D.ShowHeaders then Fl := Fl and not $0004;
    if (D.FrozenRows > 0) or (D.FrozenCols > 0) then Fl := Fl or $0108;
    if AActive then Fl := Fl or $0600;
    B.Rec($023E, XsW(Fl) + XsW(0) + XsW(0) + XsD(64) + XsW(0) + XsW(0) + XsD(0));
    if (D.FrozenRows > 0) or (D.FrozenCols > 0) then
    begin
      if (D.FrozenRows > 0) and (D.FrozenCols > 0) then J := 0
      else if D.FrozenRows > 0 then J := 2
      else J := 1;
      B.Rec($0041, XsW(Min(D.FrozenCols, XsMaxCols - 1)) + XsW(Min(D.FrozenRows, XsMaxRows - 1)) +
        XsW(Min(D.FrozenRows, XsMaxRows - 1)) + XsW(Min(D.FrozenCols, XsMaxCols - 1)) + AnsiChar(J) + #0);
    end;
    { 結合 }
    Body := '';
    J := 0;
    for I := 0 to D.MergeCount - 1 do
    begin
      Rng := D.Merges[I];
      if not InSheet(Rng.Col1, Rng.Row1) then Continue;
      Rng.Col2 := Min(Rng.Col2, XsMaxCols - 1);
      Rng.Row2 := Min(Rng.Row2, XsMaxRows - 1);
      Body := Body + Ref8(Rng);
      Inc(J);
      if J = 1026 then
      begin
        B.Rec($00E5, XsW(J) + Body);
        Body := '';
        J := 0;
      end;
    end;
    if J > 0 then B.Rec($00E5, XsW(J) + Body);
    { 条件付き書式（規則 1 つを、CONDFMT 1 つに） }
    for I := 0 to D.CondCount - 1 do
    begin
      Rule := D.CondRules[I];
      if not (Rule.Kind in [cfCellIs, cfExpression, cfText, cfBlanks, cfNoBlanks, cfErrors, cfNoErrors]) then
      begin
        Inc(CfDrop);
        Continue;
      end;
      Rng := Rule.Range;
      if not InSheet(Rng.Col1, Rng.Row1) then Continue;
      Rng.Col2 := Min(Rng.Col2, XsMaxCols - 1);
      Rng.Row2 := Min(Rng.Row2, XsMaxRows - 1);
      A := CsfColName(Rng.Col1) + IntToStr(Rng.Row1 + 1);
      Tx := '"' + StringReplace(Rule.Text, '"', '""', [rfReplaceAll]) + '"';
      F1 := '';
      F2 := '';
      Ct := 2;
      Cp := 0;
      case Rule.Kind of
        cfCellIs:
          begin
            Ct := 1;
            Cp := Ord(Rule.Op) + 1;
            F1 := Rule.F1;
            if Rule.Op in [coBetween, coNotBetween] then F2 := Rule.F2;
          end;
        cfExpression: F1 := Rule.F1;
        cfText:
          case Rule.Op of
            coNotContains: F1 := 'ISERROR(SEARCH(' + Tx + ',' + A + '))';
            coBeginsWith: F1 := 'LEFT(' + A + ',LEN(' + Tx + '))=' + Tx;
            coEndsWith: F1 := 'RIGHT(' + A + ',LEN(' + Tx + '))=' + Tx;
          else
            F1 := 'NOT(ISERROR(SEARCH(' + Tx + ',' + A + ')))';
          end;
        cfBlanks: F1 := 'LEN(TRIM(' + A + '))=0';
        cfNoBlanks: F1 := 'LEN(TRIM(' + A + '))>0';
        cfErrors: F1 := 'ISERROR(' + A + ')';
      else
        F1 := 'NOT(ISERROR(' + A + '))';
      end;
      if (Cp in [1, 2]) and (F2 = '') then begin Inc(CfDrop); Continue; end;
      if not Compile('=' + F1, xmRel, Rng.Col1, Rng.Row1, False, Rg) then begin Inc(CfDrop); Continue; end;
      Rg2 := XsW(0);
      if (F2 <> '') and not Compile('=' + F2, xmRel, Rng.Col1, Rng.Row1, False, Rg2) then begin Inc(CfDrop); Continue; end;
      B.Rec($01B0, XsW(1) + XsW((I + 1) shl 1) + Ref8(Rng) + XsW(1) + Ref8(Rng));
      B.Rec($01B1, AnsiChar(Ct) + AnsiChar(Cp) + Copy(Rg, 1, 2) + Copy(Rg2, 1, 2) + Dxfn(Rule.Format) + Copy(Rg, 3, MaxInt) +
        Copy(Rg2, 3, MaxInt));
    end;
    { ハイパーリンク }
    for I := 0 to High(Keys) do
    begin
      X := D.Cells[Keys[I]];
      if X.Link = '' then Continue;
      R := Integer(Keys[I] div CsMaxCols);
      C := Integer(Keys[I] mod CsMaxCols);
      Head := XsW(R) + XsW(R) + XsW(C) + XsW(C) + XsBytes(XsStdLink) + XsD(2);
      if X.Link[1] = '#' then
      begin
        S := Copy(X.Link, 2, MaxInt);
        B.Rec($01B8, Head + XsD(8) + XsD(Length(XsU16(S)) + 1) + XsU16Bytes(S) + #0#0);
      end
      else
        B.Rec($01B8, Head + XsD(3) + XsBytes(XsUrlMon) + XsD((Length(XsU16(X.Link)) + 1) * 2) + XsU16Bytes(X.Link) + #0#0);
    end;
    { 段階 F9：保護で許すこと（FEATHEADR：isf = 2 のシートの保護。EOF の前） }
    if D.SheetProtected then
      B.Rec($0867, XsW($0867) + XsW(0) + XsD(0) + XsD(0) + XsW(2) + #1 + XsD($FFFFFFFF) + XsD(XsProtFlags(D.ProtectAllow)));
    B.Rec($000A, '');
    Result := B.Text;
    Rep(AIdx, rsCellsOutsideTheXlsSizeRows, Out_);
    Rep(AIdx, rsFormulasThatXlsCannotHoldOnly, BadF);
    Rep(AIdx, rsConditionalFormatsThatXlsCannot, CfDrop);
    Rep(AIdx, rsTextsLongerThanCharactersTruncated, LongT);
    Rep(AIdx, rsPicturesNotSupportedInXls, D.ImageCount);     // 段階 F9
  finally
    RowSet.Free;
    B.Free;
  end;
end;

function TXsWriter.Globals(AActive: Integer; out ABoundPos: TCsIntArray): TXsBuf;
var
  G: TXsBuf;
  I, J, Dsst, RecStart, Sz, Take, P: Integer;
  Body, C, Ext, Rg, Dgg: RawByteString;
  Fl: Byte;
  U: UnicodeString;
  Id: Word;
  Nm: string;

  procedure Flush;
  begin
    G.Rec(Id, Body);
    Id := $003C;
    Body := '';
  end;

begin
  G := TXsBuf.Create;
  try
    { 名前の定義の式（定義のない名前が、増えることがある） }
    I := 0;
    while I <= High(Names) do
    begin
      CurSheet := Names[I].Scope;
      if not Names[I].Undef then
      begin
        if Compile(Names[I].Def, xmName, 0, 0, False, Rg) then Names[I].Def := Rg
        else
        begin
          Names[I].Def := '';
          Rep(-1, rsDefinedNamesThatXlsCannotHold, 1);
        end;
      end;
      Inc(I);
    end;
    G.Rec($0809, XsW($0600) + XsW($0005) + XsW($0DBB) + XsW($07CC) + XsD($000100C1) + XsD($00000106));
    G.Rec($0042, XsW(1200));
    { 段階 F9：ブックの保護（WINPROTECT・PROTECT・PASSWORD。WINDOW1 の前） }
    if (Book <> nil) and Book.LockStructure then
    begin
      G.Rec($0019, XsW(0));
      G.Rec($0012, XsW(1));
      G.Rec($0013, XsW(XsHashWord(Book.BookHash)));
    end;
    G.Rec($003D, XsW(0) + XsW(0) + XsW(16384) + XsW(8192) + XsW($38) + XsW(AActive) + XsW(0) + XsW(1) + XsW(600));
    G.Rec($0022, XsW(0));
    for I := 0 to High(FontRecs) do G.Rec($0031, FontRecs[I]);
    for I := 0 to Fmts.Count - 1 do G.Rec($041E, XsW(Integer(PtrInt(Fmts.Objects[I]))) + XsStr16(Fmts[I]));
    { XF：0〜14 は書式（スタイル）、15 は標準のセル、16 から使ったもの }
    G.Rec($00E0, XsW(0) + XsW(0) + XsW($FFF5) + #$20#0#0#0 + XsD(0) + XsD(0) + XsW($20C0));
    for I := 1 to 14 do G.Rec($00E0, XsW(0) + XsW(0) + XsW($FFF5) + #$20#0#0#$F4 + XsD(0) + XsD(0) + XsW($20C0));
    G.Rec($00E0, XsW(0) + XsW(0) + XsW($0001) + #$20#0#0#0 + XsD(0) + XsD(0) + XsW($20C0));
    for I := 0 to High(XfRecs) do G.Rec($00E0, XfRecs[I]);
    G.Rec($0293, XsW($8000) + #0#$FF);
    if Pal.Changed then
    begin
      Body := XsW(56);
      for I := 8 to 63 do
        Body := Body + AnsiChar((Pal.Rgb[I] shr 16) and $FF) + AnsiChar((Pal.Rgb[I] shr 8) and $FF) + AnsiChar(Pal.Rgb[I] and $FF) + #0;
      G.Rec($0092, Body);
    end;
    SetLength(ABoundPos, Length(Sheets));
    for I := 0 to High(Sheets) do
    begin
      ABoundPos[I] := G.Len + 4;
      Nm := Sheets[I].Name;
      if UTF8Length(Nm) > 31 then Nm := UTF8Copy(Nm, 1, 31);
      G.Rec($0085, XsD(0) + AnsiChar(Ord(Sheets[I].Visibility)) + #0 + XsStr8(Nm));
    end;
    { 参照（自分のブック・アドイン） }
    G.Rec($01AE, XsW(Length(Sheets)) + #1#4);
    if ExtNames.Count > 0 then
    begin
      G.Rec($01AE, XsW(1) + #1#$3A);
      for I := 0 to ExtNames.Count - 1 do G.Rec($0023, XsW(0) + XsD(0) + XsStr8(ExtNames[I]) + XsW(2) + #$1C#$17);
    end;
    Body := '';
    for I := 0 to High(Sheets) do Body := Body + XsW(0) + XsW(I) + XsW(I);
    J := Length(Sheets);
    if ExtNames.Count > 0 then begin Body := Body + XsW(1) + XsW($FFFE) + XsW($FFFE); Inc(J); end;
    G.Rec($0017, XsW(J) + Body);
    for I := 0 to High(Names) do
    begin
      Nm := Names[I].Name;
      if UTF8Length(Nm) > 255 then Nm := UTF8Copy(Nm, 1, 255);
      Rg := Names[I].Def;
      if Names[I].Undef or (Rg = '') then Rg := XsW(0);
      G.Rec($0018, XsW(Ord(Names[I].Hidden)) + #0 + AnsiChar(Length(XsU16(Nm))) + Copy(Rg, 1, 2) + XsW(0) +
        XsW(Names[I].Scope + 1) + #0#0#0#0 + XsStrNoCch(Nm) + Copy(Rg, 3, MaxInt));
    end;
    { 図のグループ（コメントがあれば） }
    if DgCount > 0 then
    begin
      Body := '';
      for I := 0 to High(Clusters) do Body := Body + XsD(Clusters[I].Dg) + XsD(Clusters[I].Used);
      Dgg := XsEsc($0000, $F006, XsD(SpidMax) + XsD(Length(Clusters) + 1) + XsD(ShapeCount) + XsD(DgCount) + Body) +
        XsEsc($0033, $F00B, XsW($00BF) + XsD($00080008) + XsW($0181) + XsD($08000041) + XsW($01C0) + XsD($08000040)) +
        XsEsc($0040, $F11E, XsD($0800000D) + XsD($0800000C) + XsD($08000017) + XsD($100000F7));
      G.Rec($00EB, XsEsc($000F, $F000, Dgg));
    end;
    { 文字の表（SST と EXTSST） }
    Dsst := Max(8, Length(SstList) div 128 + 1);
    Ext := XsW(Dsst);
    Id := $00FC;
    Body := XsD(SstTotal) + XsD(Length(SstList));
    for I := 0 to High(SstList) do
    begin
      U := XsU16(SstList[I]);
      C := XsChars(U, Fl);
      if Fl = 1 then Sz := 2 else Sz := 1;
      if Length(Body) + 5 + Sz > XsMaxRec then Flush;
      if I mod Dsst = 0 then
      begin
        RecStart := G.Len;
        Ext := Ext + XsD(RecStart + 4 + Length(Body)) + XsW(4 + Length(Body)) + XsW(0);
      end;
      if SstRuns[I] <> '' then
        Body := Body + XsW(Length(U)) + AnsiChar(Fl or 8) + XsW(Length(SstRuns[I]) div 4)    // 段階 F9：fRichSt・cRun
      else
        Body := Body + XsW(Length(U)) + AnsiChar(Fl);
      P := 1;
      while P <= Length(C) do
      begin
        Take := Min(Length(C) - P + 1, ((XsMaxRec - Length(Body)) div Sz) * Sz);
        Body := Body + Copy(C, P, Take);
        Inc(P, Take);
        if P <= Length(C) then
        begin
          Flush;
          Body := AnsiChar(Fl);
        end;
      end;
      { 段階 F9：並び（4 バイトずつ。区切りの境では、頭の印なしで続ける） }
      P := 1;
      while P <= Length(SstRuns[I]) do
      begin
        if Length(Body) + 4 > XsMaxRec then Flush;
        Take := Min(Length(SstRuns[I]) - P + 1, ((XsMaxRec - Length(Body)) div 4) * 4);
        Body := Body + Copy(SstRuns[I], P, Take);
        Inc(P, Take);
      end;
    end;
    Flush;
    G.Rec($00FF, Ext);
    G.Rec($000A, '');
    Result := G;
  except
    G.Free;
    raise;
  end;
end;

procedure CsWriteXls(const AFileName: string; ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer;
  const ADefFont: string; ADefSize: Double; AReport: TCsXlsxReport);
var
  W: TXsWriter;
  G: TXsBuf;
  Subs: array of RawByteString;
  Pos_: TCsIntArray;
  I, Off: Integer;
begin
  if Length(ASheets) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  if (AActive < 0) or (AActive > High(ASheets)) then AActive := 0;
  W := TXsWriter.Create(ABook, ASheets, ADefFont, ADefSize, AReport);
  G := nil;
  try
    SetLength(Subs, Length(ASheets));
    for I := 0 to High(ASheets) do Subs[I] := W.SheetStream(I, I = AActive);
    G := W.Globals(AActive, Pos_);
    Off := G.Len;
    for I := 0 to High(ASheets) do
    begin
      G.PutD(Pos_[I], Off);
      Inc(Off, Length(Subs[I]));
    end;
    for I := 0 to High(ASheets) do G.Add(Subs[I]);
    CsOleWrite(AFileName, 'Workbook', G.Text, True);
  finally
    G.Free;
    W.Free;
  end;
end;

function CsSaveXls(ABook: TCsWorkbook; const AFileName: string; const ADefFont: string; ADefSize: Double): TCsXlsxReport;
var
  L: TCsSheetList;
  I: Integer;
begin
  L := ABook.SheetList;
  if Length(L) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  Result := TCsXlsxReport.Create;
  try
    CsWriteXls(AFileName, ABook, L, 0, ADefFont, ADefSize, Result);
  except
    Result.Free;
    raise;
  end;
  for I := 0 to High(L) do L[I].SavedVer := L[I].CurVer;
end;

{ ======================  読み込み  ====================== }

type
  { CONTINUE に分かれた中身を、続けて読む（SST・STRING・TXO の文字） }
  TXsSegs = class
  public
    Segs: array of RawByteString;
    I, P: Integer;                 // いまの区切り・その中の位置（1 から）
    procedure AddSeg(const S: RawByteString);
    function B: Byte;
    function W: Word;
    function D: Cardinal;
    procedure Skip(N: Integer);
    function Chars(ACch: Integer; AWide: Boolean): string;   // 区切りの境では、頭の印を読み直す
    function Str16(out ARich: Boolean): string;
    function Str16X(out ARuns: RawByteString): string;    // 段階 F9：並び（rgRun）も読む
  end;

procedure TXsSegs.AddSeg(const S: RawByteString);
begin
  SetLength(Segs, Length(Segs) + 1);
  Segs[High(Segs)] := S;
  if Length(Segs) = 1 then begin I := 0; P := 1; end;
end;

function TXsSegs.B: Byte;
begin
  while (I <= High(Segs)) and (P > Length(Segs[I])) do begin Inc(I); P := 1; end;
  if I > High(Segs) then CsBad(rsTheXlsStringTableEndsToo);
  Result := Ord(Segs[I][P]);
  Inc(P);
end;

function TXsSegs.W: Word;
begin
  Result := B;
  Result := Result or (Word(B) shl 8);
end;

function TXsSegs.D: Cardinal;
begin
  Result := W;
  Result := Result or (Cardinal(W) shl 16);
end;

procedure TXsSegs.Skip(N: Integer);
var
  K: Integer;
begin
  for K := 1 to N do
  begin
    while (I <= High(Segs)) and (P > Length(Segs[I])) do begin Inc(I); P := 1; end;
    if I > High(Segs) then Exit;
    Inc(P);
  end;
end;

function TXsSegs.Chars(ACch: Integer; AWide: Boolean): string;
var
  U: UnicodeString;
  K: Integer;
begin
  SetLength(U, Max(0, ACch));
  for K := 1 to ACch do
  begin
    if (I <= High(Segs)) and (P > Length(Segs[I])) then
    begin
      Inc(I);
      P := 1;
      if I > High(Segs) then begin SetLength(U, K - 1); Break; end;
      AWide := Ord(Segs[I][1]) and 1 <> 0;
      P := 2;
    end;
    if I > High(Segs) then begin SetLength(U, K - 1); Break; end;
    if AWide then
    begin
      if P + 1 > Length(Segs[I]) then begin SetLength(U, K - 1); Break; end;
      U[K] := WideChar(Ord(Segs[I][P]) or (Ord(Segs[I][P + 1]) shl 8));
      Inc(P, 2);
    end
    else
    begin
      U[K] := WideChar(Ord(Segs[I][P]));
      Inc(P);
    end;
  end;
  Result := UTF8Encode(U);
end;

function TXsSegs.Str16X(out ARuns: RawByteString): string;
var
  N, Runs, K: Integer;
  Fl: Byte;
  Ext: Cardinal;
begin
  N := W;
  Fl := B;
  Runs := 0;
  Ext := 0;
  if Fl and 8 <> 0 then Runs := W;
  if Fl and 4 <> 0 then Ext := D;
  Result := Chars(N, Fl and 1 <> 0);
  SetLength(ARuns, Runs * 4);
  for K := 1 to Runs * 4 do ARuns[K] := AnsiChar(B);
  Skip(Integer(Ext));
end;

function TXsSegs.Str16(out ARich: Boolean): string;
var
  N, Runs: Integer;
  Fl: Byte;
  Ext: Cardinal;
begin
  N := W;
  Fl := B;
  Runs := 0;
  Ext := 0;
  if Fl and 8 <> 0 then Runs := W;
  if Fl and 4 <> 0 then Ext := D;
  ARich := Runs > 0;
  Result := Chars(N, Fl and 1 <> 0);
  Skip(Runs * 4 + Integer(Ext));
end;

type
  TXsSheetInfo = record
    Name, Fixed: string;
    Pos: Integer;                  // BOF の位置（0 から）
    Kind, Hidden: Byte;            // BOUNDSHEET の dt・hsState
    Ours: Integer;                 // 読むシートの順（-1 は読まない）
  end;
  TXsXti = record
    Book, First, Last: Integer;
  end;
  TXsSupbook = record
    Kind: Integer;                 // 0 自分のブック・1 アドイン・2 ほかのファイル
    Names: array of string;
  end;
  TXsNameRec = record
    Name: string;
    Itab: Integer;
    Builtin, Hidden: Boolean;
    Func: Boolean;                 // 関数の名前（_xlfn.CONCAT など。式の中で、関数の呼び出しに使う）
    Rg: RawByteString;             // cce と、トークン・配列のデータ
  end;
  TXsFontR = record
    Name: string;
    Size: Double;
    Bold, Italic, Strike: Boolean;
    Ul: TCsUnderline;
    Script: TCsFontScript;
    Icv: Integer;
  end;
  TXsIntStr = specialize TDictionary<Integer, string>;

  TXsReader = class
  public
    Data: RawByteString;
    Report: TCsXlsxReport;
    Infos: array of TXsSheetInfo;
    Ours: array of Integer;        // 読むシートの順 → Infos の番号
    FontsR: array of TXsFontR;
    Fmts: TXsIntStr;
    Xfs: array of RawByteString;
    Pal: array[0..63] of Cardinal;
    Sst: array of string;
    SstRich: array of string;      // 段階 F9：リッチテキスト（CsRichEncode の形。ふつうの文字は ''）
    Xtis: array of TXsXti;
    Books: array of TXsSupbook;
    NameRecs: array of TXsNameRec;
    Date1904: Boolean;
    Active: Integer;
    BookLock: Boolean;                              // 段階 F9：ブックの保護（PROTECT）と PASSWORD
    BookPw: Integer;
    DefFontName: string;
    DefFontSize: Double;
    DefKey: string;
    ExtHit: Boolean;               // 式の中に、ほかのファイルへの参照があった
    constructor Create;
    destructor Destroy; override;
    procedure Load(const AFileName: string);
    function RecId(P: Integer): Word;
    function RecLen(P: Integer): Integer;
    function RecBody(P: Integer): RawByteString;
    function ColorOf(AIcv: Integer; ADef: TCsColor): TCsColor;
    function RichOf(const AText: string; const ARuns: RawByteString): string;
    function StyleOfXf(AXf: Integer): TCsStyle;
    function Decompile(const ARg: RawByteString; ABaseC, ABaseR: Integer; ARel: Boolean; out AText: string): Boolean;
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
  end;

constructor TXsReader.Create;
var
  I: Integer;
begin
  inherited Create;
  Report := TCsXlsxReport.Create;
  Fmts := TXsIntStr.Create;
  for I := 0 to 63 do Pal[I] := XlIndexed[I];
  DefKey := CsStyleKey(CsDefaultStyle);
end;

destructor TXsReader.Destroy;
begin
  Report.Free;
  Fmts.Free;
  inherited Destroy;
end;

function TXsReader.RecId(P: Integer): Word;
begin
  Result := XsGetW(Data, P + 1);
end;

function TXsReader.RecLen(P: Integer): Integer;
begin
  Result := XsGetW(Data, P + 3);
end;

function TXsReader.RecBody(P: Integer): RawByteString;
begin
  Result := Copy(Data, P + 5, RecLen(P));
end;

function XsFixName(const AName: string; AIndex: Integer): string;
begin
  Result := AName;
  Result := StringReplace(StringReplace(StringReplace(Result, '/', '_', [rfReplaceAll]), '\', '_', [rfReplaceAll]), ':', '_', [rfReplaceAll]);
  Result := StringReplace(StringReplace(StringReplace(StringReplace(Result, '?', '_', [rfReplaceAll]), '*', '_', [rfReplaceAll]), '[', '_', [rfReplaceAll]), ']', '_', [rfReplaceAll]);
  while (Result <> '') and (Result[1] = '''') do Delete(Result, 1, 1);
  while (Result <> '') and (Result[Length(Result)] = '''') do Delete(Result, Length(Result), 1);
  if UTF8Length(Result) > 31 then Result := UTF8Copy(Result, 1, 31);
  if Trim(Result) = '' then Result := 'Sheet' + IntToStr(AIndex + 1);
end;

procedure TXsReader.Load(const AFileName: string);
var
  F, Body: RawByteString;
  P, I, J, N, Rich, Skipped: Integer;
  Rb: RawByteString;
  Id: Word;
  Sg: TXsSegs;
  R: Boolean;
  Q: Integer;

  procedure Old;
  begin
    CsBad(rsXlsFilesOlderThanExcelBIFF5);
  end;

begin
  F := XsReadFile(AFileName);
  if not XsOleGet(F, 'Workbook', Data) then
  begin
    if XsOleGet(F, 'Book', Data) then Old;
    CsBad(rsTheXlsFileHasNoWorkbook);
  end;
  F := '';
  if (Length(Data) < 8) or (RecId(0) <> $0809) then CsBad(rsTheXlsWorkbookHasNoBOF);
  if XsGetW(Data, 5) <> $0600 then Old;
  { ブックの部分 }
  P := 0;
  Rich := 0;
  while P + 4 <= Length(Data) do
  begin
    Id := RecId(P);
    Body := RecBody(P);
    case Id of
      $002F: CsBad(rsEncryptedPasswordProtectedXlsFiles);
      $0022: Date1904 := XsGetW(Body, 1) <> 0;
      $003D: Active := XsGetW(Body, 11);
      $0012: BookLock := XsGetW(Body, 1) <> 0;          // 段階 F9：ブックの保護
      $0013: BookPw := XsGetW(Body, 1);
      $0031:
        begin
          SetLength(FontsR, Length(FontsR) + 1);
          with FontsR[High(FontsR)] do
          begin
            Size := XsGetW(Body, 1) / 20;
            Italic := XsGetW(Body, 3) and 2 <> 0;
            Strike := XsGetW(Body, 3) and 8 <> 0;
            Icv := XsGetW(Body, 5);
            Bold := XsGetW(Body, 7) >= 600;
            case XsGetW(Body, 9) of
              1: Script := fvSuperscript;
              2: Script := fvSubscript;
            else
              Script := fvNormal;
            end;
            case XsGetB(Body, 11) of
              1: Ul := ulSingle;
              2: Ul := ulDouble;
              $21: Ul := ulSingleAccounting;
              $22: Ul := ulDoubleAccounting;
            else
              Ul := ulNone;
            end;
            Q := 15;
            Name := XsReadStr8(Body, Q);
          end;
        end;
      $041E:
        begin
          Q := 3;
          Fmts.AddOrSetValue(XsGetW(Body, 1), XsReadStr16(Body, Q));
        end;
      $00E0:
        begin
          SetLength(Xfs, Length(Xfs) + 1);
          Xfs[High(Xfs)] := Body;
        end;
      $0092:
        for I := 0 to Min(55, XsGetW(Body, 1) - 1) do
          Pal[8 + I] := (Cardinal(XsGetB(Body, 3 + I * 4)) shl 16) or (Cardinal(XsGetB(Body, 4 + I * 4)) shl 8) or XsGetB(Body, 5 + I * 4);
      $0085:
        begin
          SetLength(Infos, Length(Infos) + 1);
          with Infos[High(Infos)] do
          begin
            Pos := XsGetD(Body, 1);
            Hidden := XsGetB(Body, 5);
            Kind := XsGetB(Body, 6);
            Q := 7;
            Name := XsReadStr8(Body, Q);
            Ours := -1;
          end;
        end;
      $01AE:
        begin
          SetLength(Books, Length(Books) + 1);
          if (Length(Body) = 4) and (XsGetW(Body, 3) = $0401) then Books[High(Books)].Kind := 0
          else if (Length(Body) = 4) and (XsGetW(Body, 3) = $3A01) then Books[High(Books)].Kind := 1
          else Books[High(Books)].Kind := 2;
        end;
      $0023:
        if Length(Books) > 0 then
          with Books[High(Books)] do
          begin
            SetLength(Names, Length(Names) + 1);
            Q := 7;
            Names[High(Names)] := XsReadStr8(Body, Q);
          end;
      $0017:
        begin
          N := XsGetW(Body, 1);
          SetLength(Xtis, N);
          for I := 0 to N - 1 do
          begin
            Xtis[I].Book := XsGetW(Body, 3 + I * 6);
            Xtis[I].First := SmallInt(XsGetW(Body, 5 + I * 6));
            Xtis[I].Last := SmallInt(XsGetW(Body, 7 + I * 6));
          end;
        end;
      $0018:
        begin
          SetLength(NameRecs, Length(NameRecs) + 1);
          with NameRecs[High(NameRecs)] do
          begin
            Hidden := XsGetW(Body, 1) and 1 <> 0;
            Builtin := XsGetW(Body, 1) and $20 <> 0;
            Func := XsGetW(Body, 1) and $0002 <> 0;
            Itab := XsGetW(Body, 9);
            N := XsGetB(Body, 4);
            Q := 16;
            Name := XsReadChars(Body, Q, N, XsGetB(Body, 15) and 1 <> 0);
            Q := 16;
            if XsGetB(Body, 15) and 1 <> 0 then Inc(Q, N * 2) else Inc(Q, N);
            Rg := Copy(Body, 5, 2) + Copy(Body, Q, MaxInt);
            if SameText(Copy(Name, 1, 6), '_xlfn.') then Func := True;
          end;
        end;
      $00FC:
        begin
          Sg := TXsSegs.Create;
          try
            Sg.AddSeg(Body);
            J := P + 4 + RecLen(P);
            while (J + 4 <= Length(Data)) and (RecId(J) = $003C) do
            begin
              Sg.AddSeg(RecBody(J));
              J := J + 4 + RecLen(J);
            end;
            Sg.Skip(4);
            N := Sg.D;
            SetLength(Sst, N);
            SetLength(SstRich, N);
            for I := 0 to N - 1 do
            begin
              Sst[I] := Sg.Str16X(Rb);
              if Rb <> '' then SstRich[I] := RichOf(Sst[I], Rb);
            end;
          finally
            Sg.Free;
          end;
        end;
      $000A: Break;
    end;
    P := P + 4 + RecLen(P);
  end;
  if Length(FontsR) > 0 then
  begin
    DefFontName := FontsR[0].Name;
    DefFontSize := FontsR[0].Size;
  end;
  { 読むシート：ワークシートだけ }
  Skipped := 0;
  for I := 0 to High(Infos) do
  begin
    Infos[I].Fixed := XsFixName(Infos[I].Name, I);
    if (Infos[I].Kind = 0) and (Infos[I].Pos + 8 <= Length(Data)) and (RecId(Infos[I].Pos) = $0809) and
       (XsGetW(Data, Infos[I].Pos + 7) = $0010) then
    begin
      Infos[I].Ours := Length(Ours);
      SetLength(Ours, Length(Ours) + 1);
      Ours[High(Ours)] := I;
    end
    else Inc(Skipped);
  end;
  if Length(Ours) = 0 then CsBad(rsTheXlsFileHasNoWorksheet);
  if (Active >= 0) and (Active <= High(Infos)) and (Infos[Active].Ours >= 0) then Active := Infos[Active].Ours else Active := 0;
  if Skipped > 0 then Report.Add('', rsChartSheetsAndMacroSheetsNot, Skipped);
end;

{ 段階 F9：rgRun（ich は UTF-16 の位置・ifnt はフォントの番号）→ 並び（CsRichEncode の形） }
function TXsReader.RichOf(const AText: string; const ARuns: RawByteString): string;
var
  N, I, K, J, Cp, U16, Fi: Integer;
  Ich: array of Integer;
  Rr: TCsRichRuns;
  Ch: Byte;
begin
  N := Length(ARuns) div 4;
  SetLength(Ich, N + 1);
  { UTF-16 の位置 → コードポイントの位置 }
  J := 1;
  Cp := 0;
  U16 := 0;
  for I := 0 to N - 1 do
  begin
    K := Ord(ARuns[I * 4 + 1]) or (Ord(ARuns[I * 4 + 2]) shl 8);
    while (U16 < K) and (J <= Length(AText)) do
    begin
      Ch := Ord(AText[J]);
      if Ch >= $F0 then Inc(U16, 2) else Inc(U16);
      Inc(J);
      while (J <= Length(AText)) and ((Ord(AText[J]) and $C0) = $80) do Inc(J);
      Inc(Cp);
    end;
    Ich[I] := Cp;
  end;
  Ich[N] := CsRichTextLen(AText);
  SetLength(Rr, N);
  for I := 0 to N - 1 do
  begin
    Rr[I] := CsRichRun(Ich[I], Max(0, Ich[I + 1] - Ich[I]));
    Fi := Ord(ARuns[I * 4 + 3]) or (Ord(ARuns[I * 4 + 4]) shl 8);
    if Fi >= 4 then Dec(Fi);
    if (Fi < 0) or (Fi > High(FontsR)) then Continue;
    with FontsR[Fi] do
    begin
      Rr[I].HasFont := True;
      Rr[I].FontName := Name;
      Rr[I].FontSize := Size;
      Rr[I].Bold := Bold;
      Rr[I].Italic := Italic;
      Rr[I].Strike := Strike;
      Rr[I].Underline := Ul;
      Rr[I].Script := Script;
      if (Icv >= 0) and (Icv <= 63) then Rr[I].Color := ColorOf(Icv, CsClDefault);
    end;
  end;
  Result := CsRichEncode(CsRichNormalize(AText, Rr));
end;

function TXsReader.ColorOf(AIcv: Integer; ADef: TCsColor): TCsColor;
begin
  if (AIcv >= 0) and (AIcv <= 63) then Result := XlRgbToColor(Pal[AIcv]) else Result := ADef;
end;

function XsLineOf(ACode: Cardinal): TCsLineStyle;
var
  L: TCsLineStyle;
begin
  for L := Low(TCsLineStyle) to High(TCsLineStyle) do
    if XsLineCode[L] = ACode then Exit(L);
  Result := lsThin;
end;

function TXsReader.StyleOfXf(AXf: Integer): TCsStyle;
var
  X: RawByteString;
  Fi, Id, Dg, Fls, Fore, Back: Integer;
  B1, B2, Cl: Cardinal;
  Code, Bc: string;

  procedure Side(ASide: Integer; ADg, AIcv: Cardinal);
  begin
    if ADg = 0 then Exit;
    Result.Borders[ASide].Style := XsLineOf(ADg);
    Result.Borders[ASide].Color := ColorOf(AIcv, CsClBlack);
  end;

begin
  Result := CsDefaultStyle;
  if (AXf < 0) or (AXf > High(Xfs)) then Exit;
  X := Xfs[AXf];
  { 文字 }
  Fi := XsGetW(X, 1);
  if Fi >= 4 then Dec(Fi);
  if (Fi >= 0) and (Fi <= High(FontsR)) then
    with FontsR[Fi] do
    begin
      if (Name <> '') and not SameText(Name, DefFontName) then Result.FontName := Name;
      if (Size > 0) and (Abs(Size - DefFontSize) > 0.01) then Result.FontSize := Size;
      Result.Bold := Bold;
      Result.Italic := Italic;
      Result.Strike := Strike;
      Result.Underline := Ul;
      Result.FontScript := Script;
      if (Icv >= 0) and (Icv <= 63) then Result.FontColor := ColorOf(Icv, CsClDefault);
    end;
  { 表示形式 }
  Id := XsGetW(X, 3);
  Bc := XlBuiltinCode(Id);
  if (Bc <> '') and not (Id in [5..8, 41..44]) then Code := Bc
  else if not Fmts.TryGetValue(Id, Code) then Code := Bc;
  if SameText(Code, 'General') then Code := '';
  Result.NumFormat := Code;
  Result.NumCategory := XlCategoryOf(Code);
  { 保護・配置 }
  Result.Unlocked := XsGetW(X, 5) and 1 = 0;
  Result.FormulaHidden := XsGetW(X, 5) and 2 <> 0;
  Result.HAlign := TCsHAlign(XsGetB(X, 7) and 7);
  Result.Wrap := XsGetB(X, 7) and 8 <> 0;
  Result.VAlign := TCsVAlign(Min(4, (XsGetB(X, 7) shr 4) and 7));
  Result.Rotation := XsGetB(X, 8);
  if (Result.Rotation > 180) and (Result.Rotation <> 255) then Result.Rotation := 0;
  Result.Indent := XsGetB(X, 9) and $0F;
  Result.ShrinkToFit := XsGetB(X, 9) and $10 <> 0;
  Result.ReadingOrder := Min(2, (XsGetB(X, 9) shr 6) and 3);
  { 罫線・塗りつぶし }
  B1 := XsGetD(X, 11);
  B2 := XsGetD(X, 15);
  Cl := XsGetW(X, 19);
  Side(0, B1 and $F, (B1 shr 16) and $7F);
  Side(2, (B1 shr 4) and $F, (B1 shr 23) and $7F);
  Side(1, (B1 shr 8) and $F, B2 and $7F);
  Side(3, (B1 shr 12) and $F, (B2 shr 7) and $7F);
  Dg := (B2 shr 21) and $F;
  if (Dg <> 0) and (B1 and $C0000000 <> 0) then
  begin
    Result.Diagonal.Style := XsLineOf(Dg);
    Result.Diagonal.Color := ColorOf((B2 shr 14) and $7F, CsClBlack);
    Result.DiagDown := B1 and $40000000 <> 0;
    Result.DiagUp := B1 and $80000000 <> 0;
  end;
  Fls := (B2 shr 26) and $3F;
  Fore := Cl and $7F;
  Back := (Cl shr 7) and $7F;
  if Fls = 1 then
    Result.FillColor := ColorOf(Fore, CsClBlack)
  else if (Fls >= 2) and (Fls <= Ord(High(TCsFillPattern)) + 1) then
  begin
    Result.FillPattern := TCsFillPattern(Fls - 1);
    Result.FillColor := ColorOf(Fore, CsClBlack);
    Result.FillBack := ColorOf(Back, CsClNone);
  end;
end;

{ トークンの並び（cce・トークン・配列のデータ）→ 式の文字（= で始まる）。ARel：RefN・AreaN の基準のセル }
function TXsReader.Decompile(const ARg: RawByteString; ABaseC, ABaseR: Integer; ARel: Boolean; out AText: string): Boolean;
var
  Stack: array of TCsfNode;
  Sp, P, E, XP, I, Cnt, Cl, Id, Mn, Mx: Integer;
  T, Tk: Byte;
  N, K: TCsfNode;
  Nm: string;
  Args: array of TCsfNode;

  procedure Fail;
  begin
    raise EXsFormula.Create('xls');
  end;

  procedure Push(ANode: TCsfNode);
  begin
    if Sp > High(Stack) then SetLength(Stack, Sp * 2 + 8);
    Stack[Sp] := ANode;
    Inc(Sp);
  end;

  function Pop: TCsfNode;
  begin
    if Sp = 0 then Fail;
    Dec(Sp);
    Result := Stack[Sp];
    Stack[Sp] := nil;
  end;

  function NewN(AKind: TCsfNodeKind): TCsfNode;
  begin
    Result := TCsfNode.Create(AKind);
  end;

  { 番地（RefN は基準からの差） }
  procedure Coord(ARw, ACol: Integer; ARelN: Boolean; out ARow, AC: Integer; out AAc, AAr: Boolean);
  begin
    AAc := ACol and $4000 = 0;
    AAr := ACol and $8000 = 0;
    ARow := ARw;
    AC := ACol and $FF;
    if ARelN then
    begin
      if not AAr then ARow := (ABaseR + SmallInt(ARw) + XsMaxRows) mod XsMaxRows;
      if not AAc then AC := (ABaseC + ShortInt(ACol and $FF) + XsMaxCols) mod XsMaxCols;
    end;
  end;

  function SheetOf(AXti: Integer; out ASheet: string): Boolean;
  var
    B_: Integer;
  begin
    Result := False;
    ASheet := '';
    if (AXti < 0) or (AXti > High(Xtis)) then Fail;
    B_ := Xtis[AXti].Book;
    if (B_ < 0) or (B_ > High(Books)) or (Books[B_].Kind <> 0) then
    begin
      if (B_ >= 0) and (B_ <= High(Books)) and (Books[B_].Kind = 2) then ExtHit := True;
      Fail;
    end;
    if Xtis[AXti].First <> Xtis[AXti].Last then Fail;
    if (Xtis[AXti].First < 0) or (Xtis[AXti].First > High(Infos)) then Fail;
    if Infos[Xtis[AXti].First].Ours < 0 then Fail;
    ASheet := Infos[Xtis[AXti].First].Fixed;
    Result := True;
  end;

  function RefNode(ARw, ACol: Integer; ARelN: Boolean): TCsfNode;
  begin
    Result := NewN(nkCell);
    Coord(ARw, ACol, ARelN, Result.R1, Result.C1, Result.AC1, Result.AR1);
  end;

  function AreaNode(ARw1, ARw2, ACol1, ACol2: Integer; ARelN: Boolean): TCsfNode;
  var
    R1_, R2_, C1_, C2_: Integer;
    A1c, A1r, A2c, A2r: Boolean;
  begin
    Coord(ARw1, ACol1, ARelN, R1_, C1_, A1c, A1r);
    Coord(ARw2, ACol2, ARelN, R2_, C2_, A2c, A2r);
    if (R1_ = 0) and (R2_ = XsMaxRows - 1) then
    begin
      Result := NewN(nkCols);
      Result.C1 := Min(C1_, C2_); Result.C2 := Max(C1_, C2_); Result.AC1 := A1c; Result.AC2 := A2c;
    end
    else if (C1_ = 0) and (C2_ = XsMaxCols - 1) then
    begin
      Result := NewN(nkRows);
      Result.R1 := Min(R1_, R2_); Result.R2 := Max(R1_, R2_); Result.AR1 := A1r; Result.AR2 := A2r;
    end
    else
    begin
      Result := NewN(nkRange);
      Result.C1 := Min(C1_, C2_); Result.C2 := Max(C1_, C2_); Result.R1 := Min(R1_, R2_); Result.R2 := Max(R1_, R2_);
      Result.AC1 := A1c; Result.AR1 := A1r; Result.AC2 := A2c; Result.AR2 := A2r;
    end;
  end;

  function ErrNode(ACode: Byte): TCsfNode;
  var
    C_: TCsfErrCode;
  begin
    Result := NewN(nkErr);
    if not CsfErrorFromText(XsErrText(ACode), C_) then C_ := ecNA;
    Result.Err := C_;
  end;

  function ReadXStr(var Q: Integer): string;
  begin
    Result := XsReadStr16(ARg, Q);
  end;

  { 関数の呼び出しを作る（Args は、引数。名前の _xlfn. などは外す） }
  function CallNode(const AName: string): TCsfNode;
  var
    Q: Integer;
    S_: string;
  begin
    S_ := AName;
    repeat
      if SameText(Copy(S_, 1, 6), '_xlfn.') then Delete(S_, 1, 6)
      else if SameText(Copy(S_, 1, 6), '_xlws.') then Delete(S_, 1, 6)
      else Break;
    until False;
    if SameText(S_, 'ANCHORARRAY') and (Length(Args) = 1) then
    begin
      Result := NewN(nkSpillRef);
      Result.AddKid(Args[0]);
    end
    else if SameText(S_, 'SINGLE') and (Length(Args) = 1) then
    begin
      Result := NewN(nkIntersect);
      Result.AddKid(Args[0]);
    end
    else
    begin
      Result := NewN(nkCall);
      Result.Text := UpperCase(S_);
      Result.Orig := S_;
      for Q := 0 to High(Args) do Result.AddKid(Args[Q]);
    end;
    SetLength(Args, 0);
  end;

  procedure TakeArgs(ACount: Integer);
  var
    Q: Integer;
  begin
    if ACount > Sp then Fail;
    SetLength(Args, ACount);
    for Q := ACount - 1 downto 0 do Args[Q] := Pop;
  end;

begin
  Result := False;
  AText := '';
  Sp := 0;
  SetLength(Stack, 16);
  SetLength(Args, 0);
  E := 3 + XsGetW(ARg, 1);
  XP := E;
  P := 3;
  if E - 1 > Length(ARg) then Exit;
  try
    try
      while P < E do
      begin
        T := XsGetB(ARg, P);
        Inc(P);
        if T >= $20 then Tk := (T and $1F) or $20 else Tk := T;
        case Tk of
          $03..$0E:
            begin
              N := NewN(nkBin);
              case Tk of
                $03: N.Text := '+';
                $04: N.Text := '-';
                $05: N.Text := '*';
                $06: N.Text := '/';
                $07: N.Text := '^';
                $08: N.Text := '&';
                $09: N.Text := '<';
                $0A: N.Text := '<=';
                $0B: N.Text := '=';
                $0C: N.Text := '>=';
                $0D: N.Text := '>';
              else
                N.Text := '<>';
              end;
              K := Pop;
              N.AddKid(Pop);
              N.AddKid(K);
              Push(N);
            end;
          $12, $13, $14, $15:
            begin
              case Tk of
                $12: N := NewN(nkPos);
                $13: N := NewN(nkNeg);
                $14: N := NewN(nkPct);
              else
                N := NewN(nkParen);
              end;
              N.AddKid(Pop);
              Push(N);
            end;
          $16: Push(NewN(nkEmpty));
          $17:
            begin
              N := NewN(nkStr);
              N.Text := XsReadStr8(ARg, P);
              Push(N);
            end;
          $19:
            begin
              T := XsGetB(ARg, P);
              Cnt := XsGetW(ARg, P + 1);
              Inc(P, 3);
              if T and $04 <> 0 then Inc(P, (Cnt + 1) * 2)            // tAttrChoose：飛び先の表
              else if T and $10 <> 0 then                               // tAttrSum
              begin
                TakeArgs(1);
                Push(CallNode('SUM'));
              end;
            end;
          $1C: begin Push(ErrNode(XsGetB(ARg, P))); Inc(P); end;
          $1D:
            begin
              N := NewN(nkBool);
              N.Bool := XsGetB(ARg, P) <> 0;
              Inc(P);
              Push(N);
            end;
          $1E:
            begin
              N := NewN(nkNum);
              N.Num := XsGetW(ARg, P);
              Inc(P, 2);
              Push(N);
            end;
          $1F:
            begin
              N := NewN(nkNum);
              N.Num := XsGetF(ARg, P);
              Inc(P, 8);
              Push(N);
            end;
          $20:                                                          // 配列の定数
            begin
              Inc(P, 7);
              N := NewN(nkArray);
              Push(N);
              N.C1 := XsGetB(ARg, XP) + 1;
              N.R1 := XsGetW(ARg, XP + 1) + 1;
              Inc(XP, 3);
              for I := 1 to N.C1 * N.R1 do
              begin
                T := XsGetB(ARg, XP);
                Inc(XP);
                case T of
                  1: begin K := NewN(nkNum); K.Num := XsGetF(ARg, XP); Inc(XP, 8); end;
                  2: begin K := NewN(nkStr); K.Text := ReadXStr(XP); end;
                  4: begin K := NewN(nkBool); K.Bool := XsGetB(ARg, XP) <> 0; Inc(XP, 8); end;
                  $10: begin K := ErrNode(XsGetB(ARg, XP)); Inc(XP, 8); end;
                else
                  begin K := NewN(nkNum); Inc(XP, 8); end;
                end;
                N.AddKid(K);
              end;
            end;
          $21, $22:
            begin
              if Tk = $21 then
              begin
                Id := XsGetW(ARg, P);
                Inc(P, 2);
                if (Id < 0) or (Id > High(GXsFuncById)) then Fail;
                XsInitFuncs;
                Nm := GXsFuncById[Id];
                if (Nm = '') or not XsFuncOf(Nm, Id, Mn, Mx) then Fail;
                Cnt := Mn;
              end
              else
              begin
                Cnt := XsGetB(ARg, P) and $7F;
                Id := XsGetW(ARg, P + 1) and $7FFF;
                Inc(P, 3);
                XsInitFuncs;
                if Id = 255 then Nm := ''
                else if (Id <= High(GXsFuncById)) and (GXsFuncById[Id] <> '') then Nm := GXsFuncById[Id]
                else Fail;
              end;
              TakeArgs(Cnt);
              if Id = 255 then
              begin
                { アドインの関数：最初の引数が、名前（NameX） }
                if (Length(Args) = 0) or (Args[0].Kind <> nkName) or not Args[0].Bool then Fail;
                Nm := Args[0].Orig;
                Args[0].Free;
                Args := Copy(Args, 1, MaxInt);
              end;
              Push(CallNode(Nm));
            end;
          $23:
            begin
              I := XsGetD(ARg, P) - 1;
              Inc(P, 4);
              if (I < 0) or (I > High(NameRecs)) or NameRecs[I].Builtin then Fail;
              N := NewN(nkName);
              N.Text := UpperCase(NameRecs[I].Name);
              N.Orig := NameRecs[I].Name;
              N.Bool := NameRecs[I].Func;                               // 関数の名前の印（Excel・LibreOffice は、新しい関数をこう書く）
              Push(N);
            end;
          $24, $2C:
            begin
              Push(RefNode(XsGetW(ARg, P), XsGetW(ARg, P + 2), (Tk = $2C) or ARel));
              Inc(P, 4);
            end;
          $25, $2D:
            begin
              Push(AreaNode(XsGetW(ARg, P), XsGetW(ARg, P + 2), XsGetW(ARg, P + 4), XsGetW(ARg, P + 6), (Tk = $2D) or ARel));
              Inc(P, 8);
            end;
          $26:                                                          // 参照の計算の覚え（中身は後ろのトークン）
            begin
              Inc(P, 6);
              Cnt := XsGetW(ARg, XP);
              Inc(XP, 2 + Cnt * 8);
            end;
          $27, $28: Inc(P, 6);
          $29, $2E, $2F: Inc(P, 2);
          $2A: begin Push(ErrNode($17)); Inc(P, 4); end;
          $2B: begin Push(ErrNode($17)); Inc(P, 8); end;
          $39:
            begin
              I := XsGetW(ARg, P);
              Id := XsGetW(ARg, P + 2) - 1;
              Inc(P, 6);
              if (I < 0) or (I > High(Xtis)) then Fail;
              Cl := Xtis[I].Book;
              if (Cl < 0) or (Cl > High(Books)) then Fail;
              if Books[Cl].Kind = 2 then begin ExtHit := True; Fail; end;
              if (Id < 0) or (Id > High(Books[Cl].Names)) then Fail;
              N := NewN(nkName);
              N.Orig := Books[Cl].Names[Id];
              N.Text := UpperCase(N.Orig);
              N.Bool := True;                                           // アドインの名前の印
              Push(N);
            end;
          $3A:
            begin
              SheetOf(XsGetW(ARg, P), Nm);
              N := RefNode(XsGetW(ARg, P + 2), XsGetW(ARg, P + 4), ARel);
              N.HasSheet := True;
              N.Sheet := Nm;
              Push(N);
              Inc(P, 6);
            end;
          $3B:
            begin
              SheetOf(XsGetW(ARg, P), Nm);
              N := AreaNode(XsGetW(ARg, P + 2), XsGetW(ARg, P + 4), XsGetW(ARg, P + 6), XsGetW(ARg, P + 8), ARel);
              N.HasSheet := True;
              N.Sheet := Nm;
              Push(N);
              Inc(P, 10);
            end;
          $3C: begin Push(ErrNode($17)); Inc(P, 6); end;
          $3D: begin Push(ErrNode($17)); Inc(P, 10); end;
        else
          Fail;                                                         // 和・共通部分・範囲の演算子・表など
        end;
      end;
      if Sp <> 1 then Fail;
      if (Stack[0].Kind = nkName) and Stack[0].Bool then Fail;
      AText := CsfUnparse(Stack[0], 0, 0, False);
      Result := True;
    except
      on EXsFormula do Result := False;
    end;
  finally
    for I := 0 to Sp - 1 do Stack[I].Free;
    for I := 0 to High(Args) do Args[I].Free;
  end;
end;

type
  TXsCellR = record
    R, C, Xf: Integer;
    Kind: Char;                    // n t b x e f
    Num: Double;
    Text: string;                  // t・x の値
    Rg: RawByteString;             // 式（cce から）
    ExpR, ExpC: Integer;           // ptgExp の指す先（-1 はなし）
    CK: TCsKind;
    CText: string;
    Rich: string;                  // 段階 F9：リッチテキスト（CsRichEncode の形）
  end;
  TXsArea = record
    R1, R2, C1, C2: Integer;
    Rg: RawByteString;
  end;

function TXsReader.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
var
  Info: TXsSheetInfo;
  Cells: array of TXsCellR;
  NCell: Integer;
  Arrays, Shareds: array of TXsArea;
  ColInfos: array of record F, L, W, Xf, Fl: Integer; end;
  CfRanges: array of TCsRange;
  SidOf: specialize TDictionary<Integer, Integer>;
  NoteText: TXsIntStr;
  StylesA, CellsA, MergesA, CmA, LkA, CfA, HidC, HidR, RkA: TJSONArray;
  Rr: TCsRichRuns;
  CW, RH, CSt, RSt: TJSONObject;
  P, Depth, Len, I, J, K, N, R, C, Xf, MaxR, MaxC, DefW, StdW, DefH, FR, FC, Pics, BadF, CfBad, ExtCnt, Dval, LastObj,
    Sid, Q, Ct, Cp, L1, L2_, Pos_: Integer;
  PwH: Integer;
  Feat: Cardinal;
  HasFeat: Boolean;
  PO: TJSONObject;
  PA: TJSONArray;
  Po_: TCsProtectOption;
  Id: Word;
  Body, Rg1, Rg2: RawByteString;
  Frozen, Grid, Heads, Prot, LastNote: Boolean;
  Sg: TXsSegs;
  Rule: TCsCondRule;
  Nm, S, F1, F2, A, Lnk, Loc: string;
  One: TJSONArray;
  Fl, Fl2: Cardinal;
  Px: Integer;

  function SidFor(AXf: Integer): Integer;
  var
    St: TCsStyle;
  begin
    if SidOf.TryGetValue(AXf, Result) then Exit;
    St := StyleOfXf(AXf);
    if CsStyleKey(St) = DefKey then Result := 0
    else
    begin
      StylesA.Add(CsStyleToJson(St));
      Result := StylesA.Count - 1;
    end;
    SidOf.Add(AXf, Result);
  end;

  function IsDateXf(AXf: Integer): Boolean;
  var
    St: TCsStyle;
    Secs: TCsSecs;
  begin
    St := StyleOfXf(AXf);
    Result := False;
    if St.NumFormat = '' then Exit;
    Secs := CsSections(St.NumFormat);
    Result := (Length(Secs) > 0) and Secs[0].IsDate;
  end;

  function NewCell(AR, AC, AXf: Integer; AKind: Char): Integer;
  begin
    if NCell > High(Cells) then SetLength(Cells, NCell * 2 + 64);
    Cells[NCell] := Default(TXsCellR);
    Cells[NCell].R := AR;
    Cells[NCell].C := AC;
    Cells[NCell].Xf := AXf;
    Cells[NCell].Kind := AKind;
    Cells[NCell].ExpR := -1;
    Cells[NCell].ExpC := -1;
    Result := NCell;
    Inc(NCell);
  end;

  procedure NumCell(AR, AC, AXf: Integer; ANum: Double);
  var
    Q_: Integer;
  begin
    Q_ := NewCell(AR, AC, AXf, 'n');
    Cells[Q_].Num := ANum;
  end;

  function RkNum(V: Cardinal): Double;
  var
    Q64: QWord;
  begin
    if V and 2 <> 0 then Result := LongInt(V) shr 2
    else
    begin
      Q64 := QWord(V and $FFFFFFFC) shl 32;
      Move(Q64, Result, 8);
    end;
    if V and 2 <> 0 then Result := SarLongint(LongInt(V), 2);
    if V and 1 <> 0 then Result := Result / 100;
  end;

  function Segs(AFirst: RawByteString; AFrom: Integer): TXsSegs;
  var
    Q_: Integer;
  begin
    Result := TXsSegs.Create;
    if AFirst <> '' then Result.AddSeg(AFirst);
    Q_ := AFrom;
    while (Q_ + 4 <= Length(Data)) and (RecId(Q_) = $003C) do
    begin
      Result.AddSeg(RecBody(Q_));
      Q_ := Q_ + 4 + RecLen(Q_);
    end;
  end;

  function FindArea(const AList: array of TXsArea; AR, AC: Integer): Integer;
  var
    Q_: Integer;
  begin
    for Q_ := 0 to High(AList) do
      if (AList[Q_].R1 = AR) and (AList[Q_].C1 = AC) then Exit(Q_);
    Result := -1;
  end;

  procedure Grow(AR, AC: Integer);
  begin
    MaxR := Max(MaxR, AR);
    MaxC := Max(MaxC, AC);
  end;

  { 条件付き書式の DXFN（文字と塗りつぶし）。Q は、DXFN の始まり（1 から）。終わりの次を返す }
  function ReadDxfn(const B_: RawByteString; Q_: Integer; out APatch: TCsStylePatch): Integer;
  var
    F_: Cardinal;
    F2_: Word;
    Fi: Integer;
    Ts, TsN: Cardinal;
    Ic, Fls_, Fo, Ba: Integer;
  begin
    APatch := CsPatch([]);
    F_ := XsGetD(B_, Q_);
    F2_ := XsGetW(B_, Q_ + 4);
    Inc(Q_, 6);
    if F_ and $02000000 <> 0 then
    begin
      if F2_ and 1 <> 0 then Inc(Q_, XsGetW(B_, Q_)) else Inc(Q_, 2);
    end;
    if F_ and $04000000 <> 0 then
    begin
      Fi := Q_;
      Ts := XsGetD(B_, Fi + 68);
      TsN := XsGetD(B_, Fi + 88);
      if TsN and 2 = 0 then begin Include(APatch.Fields, spItalic); APatch.Style.Italic := Ts and 2 <> 0; end;
      if TsN and $80 = 0 then begin Include(APatch.Fields, spStrike); APatch.Style.Strike := Ts and $80 <> 0; end;
      if XsGetD(B_, Fi + 100) = 0 then begin Include(APatch.Fields, spBold); APatch.Style.Bold := XsGetW(B_, Fi + 72) >= 600; end;
      if XsGetD(B_, Fi + 96) = 0 then
      begin
        Include(APatch.Fields, spUnderline);
        case XsGetB(B_, Fi + 76) of
          1: APatch.Style.Underline := ulSingle;
          2: APatch.Style.Underline := ulDouble;
          $21: APatch.Style.Underline := ulSingleAccounting;
          $22: APatch.Style.Underline := ulDoubleAccounting;
        else
          APatch.Style.Underline := ulNone;
        end;
      end;
      Ic := Integer(XsGetD(B_, Fi + 80));
      if XsGetD(B_, Fi + 80) <> $FFFFFFFF then
      begin
        Include(APatch.Fields, spFontColor);
        APatch.Style.FontColor := ColorOf(Ic, CsClDefault);
      end;
      Inc(Q_, 118);
    end;
    if F_ and $08000000 <> 0 then Inc(Q_, 8);
    if F_ and $10000000 <> 0 then Inc(Q_, 8);
    if F_ and $20000000 <> 0 then
    begin
      Fls_ := (XsGetW(B_, Q_) shr 10) and $3F;
      Fo := XsGetW(B_, Q_ + 2) and $7F;
      Ba := (XsGetW(B_, Q_ + 2) shr 7) and $7F;
      Include(APatch.Fields, spFill);
      if (F_ and $00010000 = 0) and (Fls_ = 0) then APatch.Style.FillColor := CsClNone
      else if (F_ and $00040000 = 0) and (Ba < 64) then APatch.Style.FillColor := ColorOf(Ba, CsClNone)
      else if (F_ and $00020000 = 0) and (Fo < 64) then APatch.Style.FillColor := ColorOf(Fo, CsClNone)
      else APatch.Style.FillColor := CsClNone;
      Inc(Q_, 4);
    end;
    if F_ and $40000000 <> 0 then Inc(Q_, 2);
    Result := Q_;
  end;

  { 引用符の文字（"…"）なら True と中身 }
  function Unq(const S_: string; out AOut: string): Boolean;
  var
    Q_: Integer;
  begin
    Result := False;
    AOut := '';
    if (Length(S_) < 2) or (S_[1] <> '"') or (S_[Length(S_)] <> '"') then Exit;
    Q_ := 2;
    while Q_ < Length(S_) do
    begin
      if S_[Q_] = '"' then
      begin
        if (Q_ + 1 < Length(S_)) and (S_[Q_ + 1] = '"') then begin AOut := AOut + '"'; Inc(Q_, 2); Continue; end;
        Exit;
      end;
      AOut := AOut + S_[Q_];
      Inc(Q_);
    end;
    Result := True;
  end;

  { 式の条件を、文字・空白・エラーの規則に戻す }
  procedure Recognize(var ARule: TCsCondRule; const AF: string; const ATl: string);
  var
    Mid, Tx: string;
    L_: Integer;

    function Wrap(const APre, ASuf: string): Boolean;
    begin
      Result := (Length(AF) > Length(APre) + Length(ASuf)) and (Copy(AF, 1, Length(APre)) = APre) and
        (Copy(AF, Length(AF) - Length(ASuf) + 1, MaxInt) = ASuf);
      if Result then Mid := Copy(AF, Length(APre) + 1, Length(AF) - Length(APre) - Length(ASuf));
    end;

    procedure SetText(AOp: TCsCondOp; const AQ: string);
    begin
      ARule.Kind := cfText;
      ARule.Op := AOp;
      ARule.Text := AQ;
      ARule.F1 := '';
    end;

  begin
    if AF = 'LEN(TRIM(' + ATl + '))=0' then begin ARule.Kind := cfBlanks; ARule.F1 := ''; Exit; end;
    if AF = 'LEN(TRIM(' + ATl + '))>0' then begin ARule.Kind := cfNoBlanks; ARule.F1 := ''; Exit; end;
    if AF = 'ISERROR(' + ATl + ')' then begin ARule.Kind := cfErrors; ARule.F1 := ''; Exit; end;
    if AF = 'NOT(ISERROR(' + ATl + '))' then begin ARule.Kind := cfNoErrors; ARule.F1 := ''; Exit; end;
    if Wrap('NOT(ISERROR(SEARCH(', ',' + ATl + ')))') and Unq(Mid, Tx) then begin SetText(coContains, Tx); Exit; end;
    if Wrap('ISERROR(SEARCH(', ',' + ATl + '))') and Unq(Mid, Tx) then begin SetText(coNotContains, Tx); Exit; end;
    if Wrap('LEFT(' + ATl + ',LEN(', '') or Wrap('RIGHT(' + ATl + ',LEN(', '') then
    begin
      L_ := Length(Mid) - 3;
      if (L_ > 0) and (L_ mod 2 = 0) and (Copy(Mid, L_ div 2 + 1, 3) = '))=') and
         (Copy(Mid, 1, L_ div 2) = Copy(Mid, L_ div 2 + 4, MaxInt)) and Unq(Copy(Mid, 1, L_ div 2), Tx) then
      begin
        if AF[1] = 'L' then SetText(coBeginsWith, Tx) else SetText(coEndsWith, Tx);
        Exit;
      end;
    end;
  end;

  procedure AddLink(AR1, AR2, AC1, AC2: Integer; const ATarget: string);
  var
    R_, C_: Integer;
  begin
    if ATarget = '' then Exit;
    for R_ := AR1 to Min(AR2, AR1 + 99) do
      for C_ := AC1 to Min(AC2, AC1 + 99) do
      begin
        LkA.Add(TJSONArray.Create([R_, C_, ATarget]));
        Grow(R_, C_);
      end;
  end;

  function HStr(const B_: RawByteString; var Q_: Integer): string;
  var
    N_: Integer;
    U_: UnicodeString;
  begin
    N_ := XsGetD(B_, Q_);
    Inc(Q_, 4);
    SetLength(U_, Max(0, N_));
    if N_ > 0 then Move(B_[Q_], U_[1], Min(N_ * 2, Length(B_) - Q_ + 1));
    Inc(Q_, N_ * 2);
    while (U_ <> '') and (U_[Length(U_)] = #0) do SetLength(U_, Length(U_) - 1);
    Result := UTF8Encode(U_);
  end;

  procedure ReadHlink(const B_: RawByteString);
  var
    Q_, N_, Lb: Integer;
    F_: Cardinal;
    Cls: RawByteString;
    U_: UnicodeString;
  begin
    F_ := XsGetD(B_, 29);
    Q_ := 33;
    Lnk := '';
    Loc := '';
    if F_ and $14 = $14 then HStr(B_, Q_);                // 表示の文字
    if F_ and $80 <> 0 then HStr(B_, Q_);                 // フレームの名前
    if F_ and 1 <> 0 then
    begin
      if F_ and $100 <> 0 then Lnk := HStr(B_, Q_)
      else
      begin
        Cls := Copy(B_, Q_, 16);
        Inc(Q_, 16);
        if Cls = XsBytes(XsUrlMon) then
        begin
          Lb := XsGetD(B_, Q_);
          Inc(Q_, 4);
          N_ := Lb div 2;
          SetLength(U_, Max(0, N_));
          if N_ > 0 then Move(B_[Q_], U_[1], Min(N_ * 2, Length(B_) - Q_ + 1));
          if Pos(#0, U_) > 0 then SetLength(U_, Pos(#0, U_) - 1);
          Lnk := UTF8Encode(U_);
          Inc(Q_, Lb);
        end
        else if Cls = XsBytes(XsFileMon) then
        begin
          N_ := XsGetW(B_, Q_);                           // 上へ（..\）の数
          Lb := XsGetD(B_, Q_ + 2);
          Lnk := Copy(B_, Q_ + 6, Max(0, Lb - 1));
          Lnk := ConvertEncoding(Lnk, GetDefaultTextEncoding, EncodingUTF8);
          Inc(Q_, 6 + Lb + 24);
          Lb := XsGetD(B_, Q_);
          Inc(Q_, 4);
          if Lb > 0 then
          begin
            N_ := XsGetD(B_, Q_);
            SetLength(U_, N_ div 2);
            if N_ > 0 then Move(B_[Q_ + 6], U_[1], Min(N_, Length(B_) - Q_ - 5));
            Lnk := UTF8Encode(U_);
            Inc(Q_, Lb);
          end;
        end
        else Exit;
      end;
    end;
    if F_ and 8 <> 0 then Loc := HStr(B_, Q_);
    if Loc <> '' then
    begin
      if Lnk = '' then Lnk := '#' + Loc else Lnk := Lnk + '#' + Loc;
    end;
  end;

begin
  Info := Infos[Ours[AIndex]];
  Nm := Info.Fixed;
  SidOf := specialize TDictionary<Integer, Integer>.Create;
  NoteText := TXsIntStr.Create;
  CfA := TJSONArray.Create;
  Result := TJSONObject.Create;
  try
    StylesA := TJSONArray.Create; Result.Add('styles', StylesA);
    CellsA := TJSONArray.Create; Result.Add('cells', CellsA);
    MergesA := TJSONArray.Create; Result.Add('merges', MergesA);
    CmA := TJSONArray.Create; Result.Add('comments', CmA);
    LkA := TJSONArray.Create; Result.Add('links', LkA);
    RkA := TJSONArray.Create; Result.Add('rich', RkA);
    HidC := TJSONArray.Create; Result.Add('hiddenCols', HidC);
    HidR := TJSONArray.Create; Result.Add('hiddenRows', HidR);
    CW := TJSONObject.Create; Result.Add('colWidths', CW);
    RH := TJSONObject.Create; Result.Add('rowHeights', RH);
    CSt := TJSONObject.Create; Result.Add('colStyles', CSt);
    RSt := TJSONObject.Create; Result.Add('rowStyles', RSt);
    StylesA.Add(CsStyleToJson(CsDefaultStyle));
    NCell := 0;
    MaxR := -1; MaxC := -1;
    DefW := -1; StdW := -1; DefH := -1;
    FR := 0; FC := 0;
    Pics := 0; BadF := 0; CfBad := 0; ExtCnt := 0; Dval := 0;
    Frozen := False; Grid := True; Heads := True; Prot := False; PwH := 0; HasFeat := False; Feat := 0;
    LastObj := -1; LastNote := False;
    { レコードを、順に読む }
    P := Info.Pos;
    Depth := 0;
    while P + 4 <= Length(Data) do
    begin
      Id := RecId(P);
      Len := RecLen(P);
      if Id = $0809 then
      begin
        Inc(Depth);
        if Depth > 1 then Inc(Pics);                    // 埋め込みのグラフ
      end
      else if Id = $000A then
      begin
        Dec(Depth);
        if Depth <= 0 then Break;
      end
      else if Depth = 1 then
      begin
        Body := RecBody(P);
        case Id of
          $0225: if XsGetW(Body, 3) > 0 then DefH := Round((XsGetW(Body, 3) and $7FFF) / 15);
          $0055: DefW := XsGetW(Body, 1) * 7 + 5;
          $0099: StdW := Round(XsGetW(Body, 1) / 256 * 7);
          $007D:
            begin
              SetLength(ColInfos, Length(ColInfos) + 1);
              with ColInfos[High(ColInfos)] do
              begin
                F := XsGetW(Body, 1); L := Min(XsGetW(Body, 3), XsMaxCols - 1);
                W := XsGetW(Body, 5); Xf := XsGetW(Body, 7); Fl := XsGetW(Body, 9);
              end;
            end;
          $0208:
            begin
              R := XsGetW(Body, 1);
              Fl := XsGetD(Body, 13);
              if Fl and $40 <> 0 then begin RH.Add(IntToStr(R), Max(1, Round((XsGetW(Body, 7) and $7FFF) / 15))); Grow(R, -1); end;
              if Fl and $20 <> 0 then begin HidR.Add(R); Grow(R, -1); end;
              if Fl and $80 <> 0 then
              begin
                Sid := SidFor((Fl shr 16) and $FFF);
                if Sid <> 0 then begin RSt.Add(IntToStr(R), Sid); Grow(R, -1); end;
              end;
            end;
          $0203: NumCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), XsGetF(Body, 7));
          $027E: NumCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), RkNum(XsGetD(Body, 7)));
          $00BD:
            begin
              R := XsGetW(Body, 1);
              C := XsGetW(Body, 3);
              for I := 0 to (Len - 6) div 6 - 1 do
                NumCell(R, C + I, XsGetW(Body, 5 + I * 6), RkNum(XsGetD(Body, 7 + I * 6)));
            end;
          $00FD:
            begin
              I := XsGetD(Body, 7);
              K := NewCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), 't');
              if (I >= 0) and (I <= High(Sst)) then
              begin
                Cells[K].Text := Sst[I];
                if I <= High(SstRich) then Cells[K].Rich := SstRich[I];
              end;
            end;
          $0204, $00D6:
            begin
              Sg := Segs(Copy(Body, 7, MaxInt), P + 4 + Len);
              try
                S := Sg.Str16(LastNote);
              finally
                Sg.Free;
              end;
              LastNote := False;
              K := NewCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), 't');
              Cells[K].Text := S;
            end;
          $0205:
            begin
              if XsGetB(Body, 8) <> 0 then
              begin
                K := NewCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), 'x');
                Cells[K].Text := XsErrText(XsGetB(Body, 7));
              end
              else
              begin
                K := NewCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), 'b');
                Cells[K].Num := Ord(XsGetB(Body, 7) <> 0);
              end;
            end;
          $0201: NewCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), 'e');
          $00BE:
            begin
              R := XsGetW(Body, 1);
              C := XsGetW(Body, 3);
              for I := 0 to (Len - 6) div 2 - 1 do NewCell(R, C + I, XsGetW(Body, 5 + I * 2), 'e');
            end;
          $0006:
            begin
              K := NewCell(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), 'f');
              with Cells[K] do
              begin
                if XsGetW(Body, 13) = $FFFF then
                  case XsGetB(Body, 7) of
                    0: CK := ckText;
                    1: begin CK := ckBool; Num := Ord(XsGetB(Body, 9) <> 0); end;
                    2: begin CK := ckError; CText := XsErrText(XsGetB(Body, 9)); end;
                    3: CK := ckText;
                  else
                    CK := ckEmpty;
                  end
                else
                begin
                  CK := ckNumber;
                  Num := XsGetF(Body, 7);
                end;
                Rg := Copy(Body, 21, MaxInt);
                if (XsGetW(Body, 21) = 5) and (XsGetB(Body, 23) = $01) then
                begin
                  ExpR := XsGetW(Body, 24);
                  ExpC := XsGetW(Body, 26);
                end;
              end;
            end;
          $0207:
            if (NCell > 0) and (Cells[NCell - 1].Kind = 'f') then
            begin
              Sg := Segs(Body, P + 4 + Len);
              try
                N := Sg.W;
                Cells[NCell - 1].CText := Sg.Chars(N, Sg.B and 1 <> 0);
              finally
                Sg.Free;
              end;
            end;
          $0221:
            begin
              SetLength(Arrays, Length(Arrays) + 1);
              with Arrays[High(Arrays)] do
              begin
                R1 := XsGetW(Body, 1); R2 := XsGetW(Body, 3); C1 := XsGetB(Body, 5); C2 := XsGetB(Body, 6);
                Rg := Copy(Body, 13, MaxInt);
              end;
            end;
          $04BC:
            begin
              SetLength(Shareds, Length(Shareds) + 1);
              with Shareds[High(Shareds)] do
              begin
                R1 := XsGetW(Body, 1); R2 := XsGetW(Body, 3); C1 := XsGetB(Body, 5); C2 := XsGetB(Body, 6);
                Rg := Copy(Body, 9, MaxInt);
              end;
            end;
          $0236: Inc(BadF);                             // データテーブル
          $005D:
            begin
              LastObj := XsGetW(Body, 7);
              LastNote := (XsGetW(Body, 1) = $15) and (XsGetW(Body, 5) = $19);
              if not LastNote and (XsGetW(Body, 5) <> $14) then Inc(Pics);
            end;
          $01B6:
            if LastNote then
            begin
              N := XsGetW(Body, 11);
              S := '';
              if N > 0 then
              begin
                Sg := Segs('', P + 4 + Len);
                try
                  if Length(Sg.Segs) > 0 then S := Sg.Chars(N, Sg.B and 1 <> 0);
                finally
                  Sg.Free;
                end;
              end;
              NoteText.AddOrSetValue(LastObj, XsLf(S));
              LastNote := False;
            end;
          $001C:
            begin
              R := XsGetW(Body, 1);
              C := XsGetW(Body, 3);
              if NoteText.TryGetValue(XsGetW(Body, 7), S) then
              begin
                CmA.Add(TJSONArray.Create([R, C, S]));
                Grow(R, C);
              end;
            end;
          $023E:
            begin
              Fl := XsGetW(Body, 1);
              Grid := Fl and 2 <> 0;
              Heads := Fl and 4 <> 0;
              Frozen := Fl and 8 <> 0;
            end;
          $0041:
            begin
              FC := XsGetW(Body, 1);
              FR := XsGetW(Body, 3);
            end;
          $00E5:
            for I := 0 to XsGetW(Body, 1) - 1 do
            begin
              MergesA.Add(TJSONArray.Create([XsGetW(Body, 7 + I * 8), XsGetW(Body, 3 + I * 8), XsGetW(Body, 9 + I * 8), XsGetW(Body, 5 + I * 8)]));
              Grow(XsGetW(Body, 5 + I * 8), XsGetW(Body, 9 + I * 8));
            end;
          $01B0:
            begin
              N := XsGetW(Body, 13);
              SetLength(CfRanges, 0);
              for I := 0 to N - 1 do
              begin
                SetLength(CfRanges, Length(CfRanges) + 1);
                CfRanges[High(CfRanges)] := CsRange(XsGetW(Body, 19 + I * 8), XsGetW(Body, 15 + I * 8), XsGetW(Body, 21 + I * 8),
                  XsGetW(Body, 17 + I * 8));
              end;
            end;
          $01B1:
            begin
              Ct := XsGetB(Body, 1);
              Cp := XsGetB(Body, 2);
              L1 := XsGetW(Body, 3);
              L2_ := XsGetW(Body, 5);
              Rule := CsCondRule(cfCellIs, CsRange(0, 0, 0, 0));
              Pos_ := ReadDxfn(Body, 7, Rule.Format);
              Rg1 := XsW(L1) + Copy(Body, Pos_, L1);
              Rg2 := XsW(L2_) + Copy(Body, Pos_ + L1, L2_);
              for I := 0 to High(CfRanges) do
              begin
                Rule.Range := CfRanges[I];
                Rule.Kind := cfCellIs;
                Rule.F1 := '';
                Rule.F2 := '';
                Rule.Text := '';
                ExtHit := False;
                if not Decompile(Rg1, CfRanges[I].Col1, CfRanges[I].Row1, True, F1) then begin Inc(CfBad); Continue; end;
                F1 := Copy(F1, 2, MaxInt);
                if Ct = 1 then
                begin
                  if (Cp < 1) or (Cp > 8) then begin Inc(CfBad); Continue; end;
                  Rule.Op := TCsCondOp(Cp - 1);
                  Rule.F1 := F1;
                  if Rule.Op in [coBetween, coNotBetween] then
                  begin
                    if not Decompile(Rg2, CfRanges[I].Col1, CfRanges[I].Row1, True, F2) then begin Inc(CfBad); Continue; end;
                    Rule.F2 := Copy(F2, 2, MaxInt);
                  end;
                end
                else if Ct = 2 then
                begin
                  Rule.Kind := cfExpression;
                  Rule.Op := coBetween;
                  Rule.F1 := F1;
                  Recognize(Rule, F1, CsfColName(CfRanges[I].Col1) + IntToStr(CfRanges[I].Row1 + 1));
                end
                else begin Inc(CfBad); Continue; end;
                CfA.Add(CsCondToJson(Rule));
              end;
            end;
          $087A: Inc(CfBad);
          $01B8:
            begin
              ReadHlink(Body);
              AddLink(XsGetW(Body, 1), XsGetW(Body, 3), XsGetW(Body, 5), XsGetW(Body, 7), Lnk);
            end;
          $0012: if XsGetW(Body, 1) <> 0 then Prot := True;
          $0013: PwH := XsGetW(Body, 1);
          $0867: if (Length(Body) >= 23) and (XsGetW(Body, 13) = 2) then begin HasFeat := True; Feat := XsGetD(Body, 20); end;
          $01B2: Inc(Dval);
        end;
      end;
      P := P + 4 + Len;
    end;
    { 列 }
    if StdW > 0 then DefW := StdW;
    for I := 0 to High(ColInfos) do
      with ColInfos[I] do
        for C := F to L do
        begin
          Px := Round(W / 256 * 7);
          if (W > 0) and (Px <> DefW) and not ((DefW < 0) and (Px = 64)) then begin CW.Add(IntToStr(C), Px); Grow(-1, C); end;
          if Fl and 1 <> 0 then begin HidC.Add(C); Grow(-1, C); end;
          Sid := SidFor(Xf);
          if Sid <> 0 then begin CSt.Add(IntToStr(C), Sid); Grow(-1, C); end;
        end;
    Result.Add('sheetStyle', 0);
    { セル }
    for I := 0 to NCell - 1 do
      with Cells[I] do
      begin
        if (R >= CsMaxRows) or (C >= CsMaxCols) then Continue;
        Sid := SidFor(Xf);
        if Date1904 and IsDateXf(Xf) and ((Kind = 'n') or ((Kind = 'f') and (CK = ckNumber))) then Num := Num + 1462;
        S := '';
        A := '';
        if Kind = 'f' then
        begin
          ExtHit := False;
          K := -1;
          J := -1;
          if ExpR >= 0 then
          begin
            K := FindArea(Arrays, ExpR, ExpC);
            if K < 0 then J := FindArea(Shareds, ExpR, ExpC);
          end;
          if (K >= 0) and ((ExpR <> R) or (ExpC <> C)) then
          begin
            { 配列の式の子：値に、アンカーの印を付ける }
            A := '@' + CsfColName(ExpC) + IntToStr(ExpR + 1);
            case CK of
              ckNumber: Kind := 'n';
              ckText: begin Kind := 't'; Text := CText; end;
              ckBool: Kind := 'b';
              ckError: begin Kind := 'x'; Text := CText; end;
            else
              Kind := 'e';
            end;
          end
          else
          begin
            if K >= 0 then
            begin
              if not Decompile(Arrays[K].Rg, C, R, False, S) then S := '';
            end
            else if J >= 0 then
            begin
              if not Decompile(Shareds[J].Rg, C, R, True, S) then S := '';
              if S <> '' then S := XlLegacyFix(S);
            end
            else if ExpR < 0 then
            begin
              if not Decompile(Rg, C, R, False, S) then S := '';
              if S <> '' then S := XlLegacyFix(S);
            end;
            if S = '' then
            begin
              if ExtHit then Inc(ExtCnt) else Inc(BadF);
              case CK of
                ckNumber: Kind := 'n';
                ckText: begin Kind := 't'; Text := CText; end;
                ckBool: Kind := 'b';
                ckError: begin Kind := 'x'; Text := CText; end;
              else
                Kind := 'e';
              end;
            end;
          end;
        end;
        One := TJSONArray.Create;
        One.Add(R);
        One.Add(C);
        case Kind of
          'n': One.Add(XlRawOfNumber(Num, StyleOfXf(Xf)));
          't': One.Add(OdTextRaw(Text));
          'b': if Num <> 0 then One.Add('TRUE') else One.Add('FALSE');
          'x': One.Add(Text);
          'f': One.Add(S);
        else
          One.Add('');
        end;
        One.Add(Sid);
        if (Kind = 't') and (One.Strings[2] = '') then Kind := 'e';
        One.Add(Kind);
        if (Kind = 'n') or (Kind = 'b') or (Kind = 'f') then One.Add(CsNumToStr(Num));
        if Kind = 'f' then
        begin
          One.Add(Ord(CK));
          One.Add(CText);
          if (K >= 0) and ((Arrays[K].R2 > Arrays[K].R1) or (Arrays[K].C2 > Arrays[K].C1)) then
          begin
            One.Add(Arrays[K].R2 - Arrays[K].R1 + 1);
            One.Add(Arrays[K].C2 - Arrays[K].C1 + 1);
            One.Add(0);
          end;
        end;
        if (A <> '') and (Kind <> 'e') then One.Add(A);
        if (Kind = 'e') and (Sid = 0) then
        begin
          One.Free;
          Continue;
        end;
        CellsA.Add(One);
        if (Kind = 't') and (Rich <> '') then                   // 段階 F9：リッチテキスト
        begin
          Rr := CsRichSimplify(Text, CsRichDecode(Rich), StyleOfXf(Xf), DefFontName, DefFontSize);
          if Length(Rr) > 0 then RkA.Add(TJSONArray.Create([R, C, CsRichToJson(Rr)]));
        end;
        Grow(R, C);
      end;
    I := Max(ADefRows, Min(CsMaxRows, MaxR + 1));
    J := Max(ADefCols, Min(CsMaxCols, MaxC + 1));
    Result.Add('showGridLines', Grid);
    Result.Add('showHeaders', Heads);
    case Info.Hidden and 3 of
      1: Result.Add('visibility', 'hidden');
      2: Result.Add('visibility', 'veryHidden');
    end;
    Result.Add('rows', I);
    Result.Add('cols', J);
    if not Frozen then begin FR := 0; FC := 0; end;
    Result.Add('frozenRows', Min(FR, I - 1));
    Result.Add('frozenCols', Min(FC, J - 1));
    if DefW > 0 then Result.Add('defaultColWidth', Min(2000, DefW));
    if DefH > 0 then Result.Add('defaultRowHeight', Min(2000, DefH));
    if CfA.Count > 0 then Result.Add('condFormats', CfA) else CfA.Free;
    CfA := nil;
    { 報告 }
    if Pics > 0 then Report.Add(Nm, rsPicturesChartsAndShapes, Pics);
    { 段階 F9：シートの保護（許すことの記録がなければ、Excel の既定：セルを選ぶことだけ） }
    if Prot then
    begin
      PO := TJSONObject.Create;
      Result.Add('protect', PO);
      if PwH <> 0 then PO.Add('hash', IntToHex(PwH, 4));
      PA := TJSONArray.Create;
      PO.Add('allow', PA);
      if not HasFeat then Feat := XsProtFlags(CsDefaultProtect);
      for Po_ := Low(TCsProtectOption) to High(TCsProtectOption) do
        if Feat and (Cardinal(1) shl XsProtBits[Po_]) <> 0 then PA.Add(CsProtectNames[Po_]);
    end;
    if Dval > 0 then Report.Add(Nm, rsDataValidation, Dval);
    if CfBad > 0 then Report.Add(Nm, rsConditionalFormattingSomeTypes, CfBad);
    if ExtCnt > 0 then Report.Add(Nm, rsReferencesToOtherFiles, ExtCnt);
    if BadF > 0 then Report.Add(Nm, rsFormulasThatCouldNotBeRead, BadF);
  except
    Result.Free;
    CfA.Free;
    SidOf.Free;
    NoteText.Free;
    raise;
  end;
  SidOf.Free;
  NoteText.Free;
end;

{ ---- TCsXlsSource ---- }

constructor TCsXlsSource.Create(const AFileName: string);
begin
  inherited Create;
  FR := TXsReader.Create;
  TXsReader(FR).Load(AFileName);
  LockStructure := TXsReader(FR).BookLock;
  if LockStructure and (TXsReader(FR).BookPw <> 0) then BookHash := IntToHex(TXsReader(FR).BookPw, 4);
end;

destructor TCsXlsSource.Destroy;
begin
  FR.Free;
  inherited Destroy;
end;

function TCsXlsSource.GetReport: TCsXlsxReport;
begin
  Result := TXsReader(FR).Report;
end;

function TCsXlsSource.SheetCount: Integer;
begin
  Result := Length(TXsReader(FR).Ours);
end;

function TCsXlsSource.SheetName(AIndex: Integer): string;
begin
  with TXsReader(FR) do Result := Infos[Ours[AIndex]].Name;
end;

function TCsXlsSource.FixedName(AIndex: Integer): string;
begin
  with TXsReader(FR) do Result := Infos[Ours[AIndex]].Fixed;
end;

function TCsXlsSource.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
begin
  Result := TXsReader(FR).SheetJson(AIndex, ADefRows, ADefCols);
end;

function TCsXlsSource.ActiveSheet: Integer;
begin
  Result := TXsReader(FR).Active;
end;

function TCsXlsSource.DefFontName: string;
begin
  Result := TXsReader(FR).DefFontName;
end;

function TCsXlsSource.DefFontSize: Double;
begin
  Result := TXsReader(FR).DefFontSize;
end;

function TCsXlsSource.TakeReport: TCsXlsxReport;
begin
  Result := TXsReader(FR).Report;
  TXsReader(FR).Report := nil;
end;

function TCsXlsSource.HasNames: Boolean;
var
  I: Integer;
begin
  Result := False;
  with TXsReader(FR) do
    for I := 0 to High(NameRecs) do
      if not NameRecs[I].Builtin and not NameRecs[I].Func and (XsGetW(NameRecs[I].Rg, 1) > 0) then Exit(True);
end;

procedure TCsXlsSource.LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);
var
  E: TCsfEngine;
  Rd: TXsReader;
  I, Sc, Bad: Integer;
  Df: string;
begin
  Rd := TXsReader(FR);
  E := ABook.Engine;
  E.ClearNames;
  E.BeginUpdate;
  Bad := 0;
  try
    for I := 0 to High(Rd.NameRecs) do
      with Rd.NameRecs[I] do
      begin
        if Builtin or Func or (XsGetW(Rg, 1) = 0) then Continue;
        Sc := -1;
        if Itab > 0 then
        begin
          if (Itab - 1 > High(Rd.Infos)) or (Rd.Infos[Itab - 1].Ours < 0) or (Rd.Infos[Itab - 1].Ours > High(ASheets)) then Continue;
          Sc := ASheets[Rd.Infos[Itab - 1].Ours].SheetId;
        end;
        if not Rd.Decompile(Rg, 0, 0, False, Df) then begin Inc(Bad); Continue; end;
        E.LoadName(Name, Df, Sc, Hidden);
      end;
  finally
    E.EndUpdate;
  end;
  if (Bad > 0) and (Rd.Report <> nil) then
    Rd.Report.Add('', rsDefinedNamesThatCouldNotBe, Bad);
end;

function CsLoadXls(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
var
  Src: TCsXlsSource;
  Old, New_: TCsSheetList;
  Names: array of string;
  I, N: Integer;
  Js: TJSONObject;
begin
  Src := TCsXlsSource.Create(AFileName);
  try
    N := Src.SheetCount;
    Old := ABook.SheetList;
    SetLength(New_, N);
    SetLength(Names, N);
    for I := 0 to N - 1 do
    begin
      New_[I] := nil;
      Names[I] := Src.FixedName(I);
    end;
    try
      for I := 0 to N - 1 do
      begin
        New_[I] := ABook.NewSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, New_[I].RowCount, New_[I].ColCount);
        try
          CsImportSheetData(New_[I], Js, nil);
        finally
          Js.Free;
        end;
      end;
    except
      CsDropNew(ABook, New_);
      raise;
    end;
    CsFinishLoad(ABook, Old, New_, Names);
    Src.LoadNames(ABook, New_);
    ABook.LockStructure := Src.LockStructure;
    ABook.BookHash := Src.BookHash;
    CsResyncBook(ABook, New_, Src.Report);
    for I := 0 to N - 1 do
    begin
      New_[I].SavedVer := New_[I].CurVer;
      New_[I].Changed(dcStructure, CsAllRange);
    end;
    Result := Src.TakeReport;
  finally
    Src.Free;
  end;
end;
