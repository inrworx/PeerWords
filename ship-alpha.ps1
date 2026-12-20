# Copy PeerWords to the Alpha games host only. Does not touch gapi.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
scp index.html favicon.ico root@64.177.47.132:/var/www/games/words/
scp -r .\assets root@64.177.47.132:/var/www/games/words/
