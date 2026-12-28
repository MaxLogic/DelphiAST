# Running the parser checks

Run these PowerShell commands from the repository root with RAD Studio 12
installed in its default location. Use a fresh output directory for each build.

```powershell
$studio = "${env:ProgramFiles(x86)}\Embarcadero\Studio\23.0"
$out = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid()))
& "$studio\bin\dcc64.exe" -B -Q -NSSystem -ISource\SimpleParser "-USource;Source\SimpleParser;$studio\lib\win64\release" "-N0$out" "-E$out" Test\DelphiASTRegression.dpr
if ($LASTEXITCODE) { throw 'Build failed' }
& "$out\DelphiASTRegression.exe" Test\Snippets
if ($LASTEXITCODE) { throw 'Regression failed' }
```

For Win32, change both `dcc64` and `win64` to their 32-bit equivalents.
For RAD Studio 13, use `37.0` in the installation path.

Free Pascal 3.2.2 can use the same runner with its own RTL generics.
From PowerShell on Windows with `fpc` on PATH, run

```powershell
$out = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid()))
fpc -B -Mdelphi -FiSource\SimpleParser -FuSource -FuSource\SimpleParser "-FU$out" "-FE$out" Test\DelphiASTRegression.dpr
if ($LASTEXITCODE) { throw 'Build failed' }
& "$out\DelphiASTRegression.exe" Test\Snippets
if ($LASTEXITCODE) { throw 'Regression failed' }
```

The runner parses every `*.pas` below the supplied directory, resolving
includes from that directory as in the GUI. Use trusted local fixtures.
Then it checks syntax trees, token boundaries, conditional branches and
invalid input. An empty or missing directory, a parse failure or a failed
assertion gives a nonzero exit code. The runner checks parser behavior.
Use a compiler separately to verify that a snippet is legal Delphi.
