program DelphiASTRegression;

{$IFDEF FPC}{$MODE DELPHI}{$ELSE}{$APPTYPE CONSOLE}{$ENDIF}

uses
  SysUtils, Classes,
  DelphiAST, DelphiAST.Classes, DelphiAST.Consts,
  SimpleParser.Lexer, SimpleParser.Lexer.Types;

type
  TSnippetIncludes = class(TInterfacedObject, IIncludeHandler)
  private
    FRoot: string;
  public
    constructor Create(const Root: string);
    function GetIncludeFileContent(const ParentFileName, IncludeName: string;
      out Content, FileName: string): Boolean;
  end;

  TTestIncludes = class(TInterfacedObject, IIncludeHandler)
  public
    Calls, Levels: Integer;
    function GetIncludeFileContent(const ParentFileName, IncludeName: string;
      out Content, FileName: string): Boolean;
  end;

  TCheck = procedure(Root: TSyntaxNode);

var
  Passed, Failed: Integer;

constructor TSnippetIncludes.Create(const Root: string);
begin
  inherited Create;
  FRoot := Root;
end;

function TSnippetIncludes.GetIncludeFileContent(const ParentFileName, IncludeName: string;
  out Content, FileName: string): Boolean;
var
  Lines: TStringList;
begin
  FileName := IncludeTrailingPathDelimiter(FRoot) + IncludeName;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FileName);
    Content := Lines.Text;
    Result := True;
  finally
    Lines.Free;
  end;
end;

procedure Require(Condition: Boolean; const Reason: string);
begin
  if not Condition then
    raise Exception.Create(Reason);
end;

function Descendant(Node: TSyntaxNode; Kind: TSyntaxNodeType): TSyntaxNode;
var
  Child: TSyntaxNode;
begin
  if Node.Typ = Kind then
    Exit(Node);
  for Child in Node.ChildNodes do
  begin
    Result := Descendant(Child, Kind);
    if Assigned(Result) then
      Exit;
  end;
  Result := nil;
end;

procedure Success(const Name: string);
begin
  Inc(Passed);
  Writeln('OK ', Name);
end;

procedure Failure(const Name: string; E: Exception);
begin
  Inc(Failed);
  Writeln('FAILED ', Name, ': ', E.ClassName, ' ', E.Message);
end;

function TTestIncludes.GetIncludeFileContent(const ParentFileName, IncludeName: string;
  out Content, FileName: string): Boolean;
begin
  Inc(Calls);
  FileName := IncludeName;
  if IncludeName = 'chain.inc' then
  begin
    // A finite chain also keeps a missing depth check safe to test.
    if Calls < Levels then
      Content := #13#10'  {$I chain.inc}'
    else
      Content := '{$DEFINE REACHED}';
  end
  else if IncludeName = 'guard.inc' then
    Content := '{$IFNDEF ENTERED}{$DEFINE ENTERED}{$I guard.inc}{$ENDIF}'
  else if IncludeName = 'empty.inc' then
    Content := ''
  else
    raise Exception.Create('unexpected include "' + IncludeName + '"');
  Result := True;
end;

procedure CheckIncludes(const Name, Directives: string; Levels, ExpectedCalls: Integer;
  const ExpectedError: string = ''; UseDefines: Boolean = True);
var
  Builder: TPasSyntaxTreeBuilder;
  Handler: TTestIncludes;
  Stream: TStringStream;
  Tree: TSyntaxNode;
begin
  try
    Builder := TPasSyntaxTreeBuilder.Create;
    try
      Handler := TTestIncludes.Create;
      Builder.IncludeHandler := Handler;
      Builder.UseDefines := UseDefines;
      Handler.Levels := Levels;
      Stream := TStringStream.Create(Directives + ' unit Sample; interface implementation end.');
      try
        try
          Tree := Builder.Run(Stream);
          Tree.Free;
          Require(ExpectedError = '', 'expected ' + ExpectedError);
        except
          on E: ESyntaxTreeException do
          begin
            Require((ExpectedError <> '') and (Pos(ExpectedError, E.Message) > 0),
              'unexpected diagnostic: ' + E.Message);
            if Levels > 64 then
              Require((E.FileName = 'chain.inc') and (E.Line = 2) and (E.Col = 3),
                'wrong include origin or position');
          end;
        end;
        Require(Handler.Calls = ExpectedCalls, 'unexpected handler calls: ' + IntToStr(Handler.Calls));
      finally
        Stream.Free;
      end;
    finally
      Builder.Free;
    end;
    Success(Name);
  except
    on E: Exception do Failure(Name, E);
  end;
end;

procedure RunIncludeCases;
var
  Directives: string;
  I: Integer;
begin
  CheckIncludes('include depth boundary', '{$I chain.inc}{$IFNDEF REACHED}bad{$ENDIF}', 64, 64);
  CheckIncludes('include depth exceeded', '{$I chain.inc}', 65, 64, 'Include nesting limit');
  CheckIncludes('include depth without defines', '{$I chain.inc}', 65, 64, 'Include nesting limit', False);
  CheckIncludes('guarded re-entry', '{$I guard.inc}', 0, 2);
  Directives := '';
  for I := 1 to 80 do
    Directives := Directives + '{$I empty.inc} ';
  CheckIncludes('sequential includes', Directives, 0, 80);
  CheckIncludes('parenthesized include', '(*$INCLUDE empty.inc*)', 0, 1);
  CheckIncludes('inactive include', '{$IFDEF MISSING}(*$I empty.inc *){$ENDIF}', 0, 0);
  CheckIncludes('missing include name', '{$I }', 0, 0, 'Missing include filename');
  CheckIncludes('unterminated include', '(*$I empty.inc', 0, 0, 'Unterminated include directive');
  CheckIncludes('unterminated quoted name', '{$I ''empty.inc}', 0, 0, 'Unterminated include filename');
  CheckIncludes('empty include name', '{$I ''''}', 0, 0, 'Missing include filename');
end;

procedure CollectSnippets(const Folder: string; Files: TStrings);
var
  Entry: TSearchRec;
  Path: string;
begin
  Path := IncludeTrailingPathDelimiter(Folder);
  if FindFirst(Path + '*', faAnyFile, Entry) <> 0 then
    Exit;
  try
    repeat
      if (Entry.Name = '.') or (Entry.Name = '..') then Continue;
      if (Entry.Attr and faDirectory) <> 0 then
        CollectSnippets(Path + Entry.Name, Files)
      else if SameText(ExtractFileExt(Entry.Name), '.pas') then
        Files.Add(Path + Entry.Name);
    until FindNext(Entry) <> 0;
  finally
    FindClose(Entry);
  end;
end;

procedure RunSnippets(const Folder: string);
var
  Files: TStringList;
  FileName: string;
  Tree: TSyntaxNode;
begin
  Files := TStringList.Create;
  try
    CollectSnippets(Folder, Files);
    Require(Files.Count > 0, 'No Pascal snippets found in ' + Folder);
    Files.Sort;
    for FileName in Files do
      try
        Tree := TPasSyntaxTreeBuilder.Run(FileName, False, TSnippetIncludes.Create(Folder));
        Tree.Free;
        Success(FileName);
      except
        on E: Exception do Failure(FileName, E);
      end;
  finally
    Files.Free;
  end;
end;

procedure RunCase(const Name, Source: string; Check: TCheck = nil;
  Reject: Boolean = False; const Diagnostic: string = '');
var
  Builder: TPasSyntaxTreeBuilder;
  Stream: TStringStream;
  Tree: TSyntaxNode;
begin
  try
    Builder := TPasSyntaxTreeBuilder.Create;
    try
      Stream := TStringStream.Create(Source);
      try
        try
          Tree := Builder.Run(Stream);
        except
          on E: ESyntaxTreeException do
          begin
            if not Reject then
              raise;
            if Diagnostic <> '' then
              Require(Pos(Diagnostic, E.Message) > 0, 'unexpected diagnostic: ' + E.Message);
            Success(Name);
            Exit;
          end;
        end;
        try
          Require(not Reject, 'invalid source accepted');
          if Assigned(Check) then
            Check(Tree);
        finally
          Tree.Free;
        end;
      finally
        Stream.Free;
      end;
    finally
      Builder.Free;
    end;
    Success(Name);
  except
    on E: Exception do Failure(Name, E);
  end;
end;

procedure CheckConvention(Root: TSyntaxNode);
var
  Node: TSyntaxNode;
begin
  Node := Root.FindNode([ntInterface, ntTypeSection, ntTypeDecl, ntType]);
  Require(Assigned(Node), 'missing procedural type');
  Require(Node.GetAttribute(anName) = 'procedure', 'procedure name changed');
  Require(SameText(Node.GetAttribute(anCallingConvention), 'winapi'), 'missing WinAPI metadata');
end;

procedure CheckMethod(Root: TSyntaxNode);
var
  Node, Body: TSyntaxNode;
begin
  Node := Root.FindNode([ntImplementation, ntMethod]);
  Require(Assigned(Node), 'missing method');
  Require(Node.GetAttribute(anName) = 'TBox.Run', 'qualified name missing on method');
  Body := Node.FindNode(ntStatements);
  Require(Assigned(Body) and (Body.Line = 3), 'wrong statement block position');
  Require((Node is TCompoundSyntaxNode) and (TCompoundSyntaxNode(Node).EndLine = 5),
    'expected method end at the next token');
end;

procedure CheckHelper(Root: TSyntaxNode);
var
  Dot: TSyntaxNode;
begin
  Dot := Descendant(Root, ntDot);
  Require(Assigned(Dot), 'missing member access');
  Require(Assigned(Descendant(Dot, ntLiteral)), 'missing literal receiver');
  Require(Assigned(Descendant(Dot, ntIdentifier)), 'missing helper identifier');
end;

procedure CheckStorage(Root: TSyntaxNode);
var
  Seen: string;

  procedure Visit(Node: TSyntaxNode);
  var
    Child, Name: TSyntaxNode;
    Key: string;
  begin
    if Node.Typ in [ntProperty, ntMethod] then
      Require(Node.GetAttribute(anClass) = 'true', 'lost class method or property')
    else if Node.Typ in [ntField, ntConstant] then
    begin
      Name := Node.FindNode(ntName);
      Require(Name is TValuedSyntaxNode, 'member name missing');
      Key := TValuedSyntaxNode(Name).Value;
      Require((Node.GetAttribute(anClass) = 'true') = (Pos(Key, 'ABC') > 0),
        'wrong class storage for ' + Key);
      Seen := Seen + Key;
    end;
    for Child in Node.ChildNodes do Visit(Child);
  end;

begin
  Seen := '';
  Visit(Root);
  Require(Seen = 'ABCIDKE', 'missing or duplicated fields: ' + Seen);
end;

procedure CheckAttributedFields(Root: TSyntaxNode);
var
  Owner, Child: TSyntaxNode;
  Seen: string;
begin
  Owner := Root.FindNode([ntInterface, ntTypeSection, ntTypeDecl, ntType]);
  Seen := '';
  for Child in Owner.ChildNodes do
    case Child.Typ of
      ntAttributes:
        begin
          Require(Assigned(Child.FindNode(ntAttribute)), 'lost attribute');
          Seen := Seen + '@';
        end;
      ntField:
        begin
          Require(Child.GetAttribute(anClass) = 'true', 'class field became instance field');
          Seen := Seen + 'F';
        end;
      ntMethod:
        begin
          Require(not Child.HasAttribute(anClass), 'instance method became class method');
          Seen := Seen + 'M';
        end;
    end;
  Require(Seen = '@FFF@M', 'unexpected member order: ' + Seen);
end;

procedure CheckHintAlignment(Root: TSyntaxNode);
var
  Node: TSyntaxNode;
begin
  Node := Descendant(Root, ntType);
  Require(Node.GetAttribute(anAlign) = '8', 'hint became part of the alignment');
  Require(not Assigned(Node.FindNode(ntExpression)), 'simple alignment gained an expression');
end;

procedure CheckAlignment(Root: TSyntaxNode);
var
  Node: TSyntaxNode;
begin
  Node := Descendant(Root, ntType);
  Require(Assigned(Node), 'record missing');
  Require(Node.GetAttribute(anAlign) = '(SizeOf(Integer)*2)', 'incomplete alignment expression');
end;

procedure CheckShift(Root: TSyntaxNode);
begin
  Require(Descendant(Root, ntType).GetAttribute(anAlign) = '1 shl 2',
    'alignment tokens run together');
end;

procedure CheckSimpleAlignment(Root: TSyntaxNode);
var
  Node: TSyntaxNode;
begin
  Node := Descendant(Root, ntType);
  Require(Node.GetAttribute(anAlign) = '(N)', 'incomplete parenthesized alignment');
  Require(Assigned(Node.FindNode(ntRoundOpen)) and Assigned(Node.FindNode(ntRoundClose)),
    'simple alignment tree changed');
end;

procedure CheckNumbers;
var
  Lex: TmwPasLex;

  procedure Expect(Kind: TptTokenKind; const Text: string; Offset: Integer);
  begin
    Require((Lex.TokenID = Kind) and (Lex.Token = Text) and (Lex.TokenPos = Offset),
      'unexpected token ' + Lex.Token + ' at ' + IntToStr(Lex.TokenPos));
    Lex.NextNoJunk;
  end;

begin
  Lex := TmwPasLex.Create;
  try
    Lex.Origin := '42.ToString 1. 1.25e-3 2E+4 1..10';
    Expect(ptIntegerConst, '42', 0);
    Expect(ptPoint, '.', 2);
    Expect(ptIdentifier, 'ToString', 3);
    Expect(ptFloat, '1.', 12);
    Expect(ptFloat, '1.25e-3', 15);
    Expect(ptFloat, '2E+4', 23);
    Expect(ptIntegerConst, '1', 28);
    Expect(ptDotDot, '..', 29);
    Expect(ptIntegerConst, '10', 31);
  finally
    Lex.Free;
  end;
  Success('numeric token boundaries');
end;

procedure CheckBranch(Root: TSyntaxNode);
var
  Name: TSyntaxNode;
begin
  Name := Root.FindNode([ntInterface, ntConstants, ntConstant, ntName]);
  Require((Name is TValuedSyntaxNode) and (TValuedSyntaxNode(Name).Value = 'Selected'),
    'wrong conditional branch');
end;

procedure RunContracts;
const
  Header = 'unit Sample; interface ';
  Impl = 'implementation ';
  Tail = ' end.';
  Body = Header + Impl + 'procedure P; begin ';
  Finish = ' end;' + Tail;
  RecordDecl = Header + 'type TRec = record X: Integer; end align ';
begin
  RunCase('method name and lines', Header + Impl + #13#10 +
    'procedure TBox.Run;'#13#10'begin'#13#10'end;'#13#10'end.', CheckMethod);
  RunCase('WinAPI callback', Header + 'uses Winapi.Windows; type TCallback = procedure; winapi; ' +
    Impl + Tail, CheckConvention);
  RunCase('stdcall callback', Header + 'type TCallback = procedure; stdcall; ' + Impl + Tail);
  RunCase('WinAPI routines', Header + 'procedure P; WinApi; ' + Impl +
    'procedure P; WinApi; begin end;' + Tail);
  RunCase('WinAPI reference', Header + 'type TRef = reference to procedure winapi; ' + Impl + Tail);
  RunCase('WinAPI anonymous routine', Header + 'type TRef = reference to procedure winapi; ' +
    Impl + 'procedure P; var F: TRef; begin F := procedure winapi begin end; end;' + Tail);
  RunCase('WinAPI identifier', Header + 'type TBox = class class var WinApi: Integer; end; ' +
    Impl + Tail);
  RunCase('integer helper', Body + '42.ToString;' + Finish, CheckHelper);
  RunCase('underscored helper', Body + '42._Format;' + Finish, CheckHelper);
  RunCase('string helper', Body + '''can''''t''.Trim.ToUpper;' + Finish, CheckHelper);
  RunCase('float helper', Body + '1.5.ToString;' + Finish, CheckHelper);
  RunCase('missing member', Body + '''abc''.;' + Finish, nil, True, 'Missing expression operand');
  RunCase('missing right operand', Body + 'X := 1 * 2 + ;' + Finish, nil, True,
    'Missing expression operand');
  RunCase('missing unary operand', Body + 'X := not ;' + Finish, nil, True,
    'Missing expression operand');
  RunCase('bare number', Body + '42;' + Finish, nil, True);
  RunCase('bare string', Body + '''abc'';' + Finish, nil, True);
  RunCase('numbers and labels', Header + 'const R = 1.; F = 1.25e-3; type T = 1..10; ' +
    Impl + 'procedure P; label 42; begin 42: P; end;' + Tail);
  RunCase('class storage', Header + 'type TBox = class public class var A, B: Integer; ' +
    'C: record I: Integer; end; public D: Integer; const K = 1; ' +
    'public E: Integer; class property Value: Integer read A; class procedure Run; end; ' +
    Impl + 'class procedure TBox.Run; begin end;' + Tail, CheckStorage);
  RunCase('attributed class fields', Header + 'type TBox = class class var [Unsafe] A: TObject; ' +
    'Name: string; B: Integer; [Unsafe] procedure P; end; ' +
    Impl + 'procedure TBox.P; begin end;' + Tail, CheckAttributedFields);
  RunCase('contextual class fields', Header + 'type TBox = class [Unsafe] class var ' +
    'Name, Index, Default: string; [Unsafe] procedure P; end; ' +
    Impl + 'procedure TBox.P; begin end;' + Tail, CheckAttributedFields);
  RunCase('alignment before hint', RecordDecl + '8 deprecated; ' + Impl + Tail, CheckHintAlignment);
  RunCase('alignment expression', RecordDecl + '(SizeOf(Integer) * 2); ' + Impl + Tail, CheckAlignment);
  RunCase('bare alignment expression', RecordDecl + 'SizeOf(Integer) * 2; ' + Impl + Tail);
  RunCase('positive alignment', RecordDecl + '+4; ' + Impl + Tail);
  RunCase('parenthesized alignment prefix', RecordDecl + '(2) * 2; ' + Impl + Tail);
  RunCase('shift alignment', RecordDecl + '1 shl 2; ' + Impl + Tail, CheckShift);
  RunCase('simple alignment', Header + 'const N=8; type TRec = record X: Integer; ' +
    'end align (N); ' + Impl + Tail, CheckSimpleAlignment);
  RunCase('empty alignment', RecordDecl + '(); ' + Impl + Tail, nil, True);
  RunCase('missing alignment close', RecordDecl + '(8; ' + Impl + Tail, nil, True);
  RunCase('missing procedure separator', Header + 'procedure P procedure Q; ' + Impl + Tail, nil, True);
  RunCase('unterminated multiline', Body + 'S := ' + #39#39#39#10'open'#10, nil, True);
  RunCase('adjacent generic defaults', Header + 'type TBox<T>=class end; ' +
    'procedure P(X:TBox<Integer>=nil); ' + Impl + 'procedure P; begin if 2>=1 then P; end;' + Tail);
  RunCase('conditional precedence', Header + '{$DEFINE PRESENT}{$IF Defined (PRESENT) or ' +
    'Defined(MISSING) and Defined(MISSING)}const Selected=1;{$ELSE}const Wrong=2;{$IFEND}' +
    Impl + Tail, CheckBranch);
  RunCase('decisive conditional', Header + '{$DEFINE PRESENT}{$IF Declared(TMissing) or ' +
    'Defined(PRESENT)}const Selected=1;{$ELSE}const Wrong=2;{$IFEND}' + Impl + Tail, CheckBranch);
  RunCase('malformed version', Header + '{$DEFINE PRESENT}{$IF Defined(PRESENT) or ' +
    '(CompilerVersion >= 23.0.1)}const Wrong=1;{$ELSE}const Selected=2;{$IFEND}' +
    Impl + Tail, CheckBranch);
end;

begin
  try
    Require(ParamCount = 1, 'Usage: DelphiASTRegression <snippet-directory>');
    RunSnippets(ExpandFileName(ParamStr(1)));
    RunIncludeCases;
    RunContracts;
    CheckNumbers;
  except
    on E: Exception do Failure('runner', E);
  end;
  Writeln(Passed, ' passed, ', Failed, ' failed');
  if Failed <> 0 then ExitCode := 1;
end.
