@echo off
rem Checagem so de leitura antes de apresentar: nao sobe, nao para e nao muda
rem nada. Confere Docker, Postgres, site, CDN, pacote do catalogo, Release do
rem GitHub e acesso publico (Tailscale Funnel, D-015).
rem Rode depois do iniciar_demo.bat (e do abrir_acesso_publico.bat, se for usar).
setlocal EnableDelayedExpansion
for %%I in ("%~dp0..") do set RAIZ=%%~fI
set OK=0
set FALHAS=0
set TS=C:\Program Files\Tailscale\tailscale.exe
set REL=https://github.com/migs39/tcc/releases/latest/download/LivrariaOT-cliente.zip
set DEB=livraria-ot_1.2_amd64.deb
set RELDEB=https://github.com/migs39/tcc/releases/latest/download/%DEB%
set TMPV=%TEMP%\verificar_demo
if not exist "%TMPV%" mkdir "%TMPV%"
set PSC=powershell -NoProfile -Command "$ProgressPreference='SilentlyContinue'; $ErrorActionPreference='Stop';

echo === Livraria OT: checagem da demo
echo.
echo -- Local
docker info >nul 2>&1
call :resultado "Docker Desktop no ar"
set PG=ausente
for /f %%S in ('docker inspect -f "{{.State.Health.Status}}" tcc-postgres-1 2^>nul') do set PG=%%S
if "!PG!"=="healthy" (call :ok "Postgres pronto") else (call :falha "Postgres pronto [estado: !PG!]")
call :codigo http://localhost:8080/
if "!COD!"=="200" (call :ok "site responde em :8080") else (call :falha "site responde em :8080 [HTTP !COD!]")
call :codigo http://localhost:8081/
if "!COD!"=="303" (call :ok "CDN responde em :8081") else (call :falha "CDN responde em :8081 [HTTP !COD!]")
%PSC% $h=Invoke-RestMethod http://localhost:8080/catalogo/hash; Invoke-WebRequest -UseBasicParsing http://localhost:8080/catalogo.zip -OutFile '%TMPV%\catalogo.zip'; if ((Get-FileHash '%TMPV%\catalogo.zip').Hash -ieq $h.sha256) { exit 0 } else { exit 1 }" >nul 2>&1
call :resultado "pacote do catalogo igual ao hash publico (D-007)"

echo.
echo -- Programa local publicado (D-015)
%PSC% Invoke-WebRequest -UseBasicParsing '%REL%' -OutFile '%TMPV%\release.zip'; $r=(Get-FileHash '%TMPV%\release.zip').Hash; $p=(Invoke-WebRequest -UseBasicParsing http://localhost:8080/).Content; if ($p -match $r) { exit 0 } else { exit 1 }" >nul 2>&1
call :resultado "SHA-256 do Release igual ao da pagina do site"
%PSC% if ((Get-FileHash '%TMPV%\release.zip').Hash -eq (Get-FileHash '%RAIZ%\bin\LivrariaOT-cliente.zip').Hash) { exit 0 } else { exit 1 }" >nul 2>&1
call :resultado "Release igual ao bin\LivrariaOT-cliente.zip"
%PSC% Invoke-WebRequest -UseBasicParsing '%RELDEB%' -OutFile '%TMPV%\release.deb'; $r=(Get-FileHash '%TMPV%\release.deb').Hash; $p=(Invoke-WebRequest -UseBasicParsing http://localhost:8080/).Content; if ($p -match $r) { exit 0 } else { exit 1 }" >nul 2>&1
call :resultado "SHA-256 do .deb de Linux no Release igual ao da pagina"
%PSC% if ((Get-FileHash '%TMPV%\release.deb').Hash -eq (Get-FileHash '%RAIZ%\bin\%DEB%').Hash) { exit 0 } else { exit 1 }" >nul 2>&1
call :resultado "Release igual ao bin\%DEB%"

echo.
echo -- Acesso publico (Tailscale Funnel)
if not exist "%TS%" (
  call :falha "Tailscale instalado"
  goto fim
)
set TSE=desconhecido
set NOME=
for /f "delims=" %%S in ('%PSC% $s=& '%TS%' status --json | ConvertFrom-Json; $s.BackendState; $s.Self.DNSName.TrimEnd('.')" 2^>nul') do (
  if "!TSE!"=="desconhecido" (set TSE=%%S) else (set NOME=%%S)
)
if "!TSE!"=="Running" (call :ok "Tailscale logado") else (
  call :falha "Tailscale logado [estado: !TSE!; rode tailscale login]"
  goto fim
)
findstr /m /c:"!NOME!" "%RAIZ%\bin\livraria.exe" >nul 2>&1
call :resultado "cliente publicado aponta para !NOME!"
call :codigo https://!NOME!/
if "!COD!"=="200" (call :ok "site publico em https://!NOME!/") else (call :falha "site publico em https://!NOME!/ [HTTP !COD!; site local e Funnel no ar?]")
call :codigo https://!NOME!:8443/
if "!COD!"=="303" (call :ok "CDN publica em https://!NOME!:8443/") else (call :falha "CDN publica em https://!NOME!:8443/ [HTTP !COD!; CDN local e Funnel no ar?]")

:fim
echo.
echo === !OK! ok, !FALHAS! falha(s)
rmdir /s /q "%TMPV%" >nul 2>&1
pause
if !FALHAS! gtr 0 exit /b 1
exit /b 0

:codigo
set COD=000
for /f %%C in ('curl -s -o nul -m 15 -w "%%{http_code}" %1') do set COD=%%C
exit /b

:resultado
if errorlevel 1 (call :falha %1) else (call :ok %1)
exit /b

:ok
set /a OK+=1
echo   OK     %~1
exit /b

:falha
set /a FALHAS+=1
echo   FALHA  %~1
exit /b
