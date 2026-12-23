# The .NET exe holds the path of its dll as text with spare room after it. Point it at "app\<name>.dll",
# so the exe can sit alone above the "app" folder. usage: set-exe-folder.ps1 <exe in> <exe out>
param($In, $Out)
$ErrorActionPreference = 'Stop'
$latin = [Text.Encoding]::GetEncoding(28591)   # 1 byte = 1 char
$text = $latin.GetString([IO.File]::ReadAllBytes($In))
$dll = [IO.Path]::GetFileNameWithoutExtension($In) + '.dll'
$new = 'app\' + $dll
$at = $text.IndexOf($dll + ("`0" * 8))
if ($at -lt 0 -or $text.IndexOf($dll + ("`0" * 8), $at + 1) -ge 0) { throw "dll name not found exactly once in $In" }
[IO.File]::WriteAllBytes($Out, $latin.GetBytes($text.Remove($at, $new.Length).Insert($at, $new)))
