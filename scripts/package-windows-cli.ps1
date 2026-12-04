$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'bootstrap-windows-rust.ps1')
& (Join-Path $PSScriptRoot 'bootstrap-windows-python.ps1')
foreach ($tool in @('cargo', 'node', 'git', 'tar')) {
    Get-Command $tool -ErrorAction Stop | Out-Null
}
if ($env:SQLN_RELEASE_CHANNEL -ne 'dev') { throw 'Internal packages require dev' }
if (-not $env:SQLN_DEFAULT_HUB_URL) { throw 'SQLN_DEFAULT_HUB_URL is required' }
if (-not $env:SQLN_BUILD_SHA) { throw 'SQLN_BUILD_SHA is required' }
$version = [regex]::Match((Get-Content Cargo.toml -Raw), '(?m)^version = "([^"]+)"').Groups[1].Value
if (-not $version) { throw 'Cargo package version is missing' }
$shortSha = $env:SQLN_BUILD_SHA.Substring(0, 12)
$env:SQLN_BUILD_VERSION = "$version-$env:SQLN_RELEASE_CHANNEL+$shortSha"
$target = 'x86_64-pc-windows-msvc'
$env:CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS = '-Ctarget-feature=+crt-static'
& rustup target add $target
if ($LASTEXITCODE -ne 0) { throw 'Rust target installation failed' }
foreach ($tool in @('git', 'bundledLfs')) {
    & node scripts/prepare-windows-test-tools.mjs . $tool
    if ($LASTEXITCODE -ne 0) { throw "Git runtime download failed: $tool" }
}
& python scripts/prepare-git-runtime.py $target .cache/git-runtime/payload.tar.gz --cache .cache/test-lfs
if ($LASTEXITCODE -ne 0) { throw 'Git runtime preparation failed' }
$env:SQLN_GIT_RUNTIME_ARCHIVE = (Resolve-Path '.cache/git-runtime/payload.tar.gz').Path
& cargo build --locked --release --features bundled-git --target $target --bin sqln
if ($LASTEXITCODE -ne 0) { throw 'Bundled CLI build failed' }
$binary = "target/$target/release/sqln.exe"
& node scripts/verify-windows-cli.mjs $binary
if ($LASTEXITCODE -ne 0) { throw 'Windows executable verification failed' }
$actualVersion = & $binary --version
if ($LASTEXITCODE -ne 0 -or $actualVersion -ne "sqln $env:SQLN_BUILD_VERSION") { throw "Unexpected version: $actualVersion" }
$env:SQLN_NPM_SMOKE_BINARY = (Resolve-Path $binary).Path
$env:SQLN_NPM_SMOKE_VERSION = $env:SQLN_BUILD_VERSION
& node npm/smoke.mjs
if ($LASTEXITCODE -ne 0) { throw 'Windows npm installation smoke test failed' }
$package = 'dist/package'
New-Item -ItemType Directory -Force $package | Out-Null
Copy-Item $binary "$package/sqln.exe"
$tree = & git rev-parse 'HEAD^{tree}'
if ($LASTEXITCODE -ne 0 -or $tree -notmatch '^[0-9a-f]{40}$') { throw 'Cannot identify the packaged tree' }
@"
channel=$env:SQLN_RELEASE_CHANNEL
version=$env:SQLN_BUILD_VERSION
commit=$env:SQLN_BUILD_SHA
tree=$tree
hub=$env:SQLN_DEFAULT_HUB_URL
target=$target
"@ | Set-Content "$package/BUILD-INFO.txt" -Encoding utf8
@'
Sqlana CLI installation for Windows x64

Extract the archive, add its directory to your user PATH, and run:
  .\sqln.exe --version
  .\sqln.exe setup

Verify the executable with Get-FileHash .\sqln.exe -Algorithm SHA256 against SHA256SUMS.
'@ | Set-Content "$package/INSTALL.txt" -Encoding utf8
$hash = (Get-FileHash "$package/sqln.exe" -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  sqln.exe" | Set-Content "$package/SHA256SUMS" -Encoding ascii
$archive = "dist/sqln-$env:SQLN_RELEASE_CHANNEL-$shortSha-$target.tar.gz"
& tar -C $package -czf $archive sqln.exe BUILD-INFO.txt INSTALL.txt SHA256SUMS
if ($LASTEXITCODE -ne 0) { throw 'Windows artifact packaging failed' }
$receipt = & tar -xzOf $archive BUILD-INFO.txt
if ($LASTEXITCODE -ne 0 -or $receipt -cnotcontains "commit=$env:CI_COMMIT_SHA" -or
    $receipt -cnotcontains "tree=$tree" -or $receipt -cnotcontains "target=$target") {
    throw 'Archived Windows package does not match the validated checkout and target'
}
Write-Output "built $archive"
