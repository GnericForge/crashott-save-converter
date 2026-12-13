# Conversor de partidas de Crash of the Titans — PS2 a CrashRecomp
# Interfaz nativa de Windows PowerShell; no requiere Python ni instalaciones.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:cardPath = $null
$script:saves = @()
$script:portRoot = Join-Path $env:LOCALAPPDATA 'Programs\Crash of the Titans\userdata\content\B13EBABEBABEBABE\565507E4\00000001'
$script:portSaves = @()

function U16LE([byte[]]$b,[int]$o) { [BitConverter]::ToUInt16($b,$o) }
function U32LE([byte[]]$b,[int]$o) { [BitConverter]::ToUInt32($b,$o) }
function U32BE([byte[]]$b,[int]$o) { [uint32](([uint64]$b[$o] -shl 24) -bor ([uint64]$b[$o+1] -shl 16) -bor ([uint64]$b[$o+2] -shl 8) -bor [uint64]$b[$o+3]) }
function BytesEqual([byte[]]$a,[int]$ao,[byte[]]$b,[int]$bo,[int]$count) {
    for ($i=0; $i -lt $count; $i++) { if ($a[$ao+$i] -ne $b[$bo+$i]) { return $false } }; return $true
}
function Read-PS2Saves([string]$path) {
    [byte[]]$b = [IO.File]::ReadAllBytes($path)
    $magic = [Text.Encoding]::ASCII.GetString($b,0,[Math]::Min(28,$b.Length))
    if ($b.Length -lt 512 -or $magic -ne 'Sony PS2 Memory Card Format ') { throw 'No parece una tarjeta virtual PS2 de formato estándar.' }
    $page=[int](U16LE $b 40); $ppc=[int](U16LE $b 42); $clusters=[int](U32LE $b 48); $alloc=[int](U32LE $b 52); $root=[int](U32LE $b 60)
    if ($page -le 0 -or $ppc -le 0 -or $clusters -le 0 -or $clusters -gt 10000 -or ($b.Length % ($clusters*$ppc)) -ne 0) { throw 'La estructura de la tarjeta no es compatible.' }
    $stride=[int]($b.Length/($clusters*$ppc)); if ($stride -ne $page -and $stride -ne ($page+[int]($page/32))) { throw 'No se reconoce el formato de bloques de esta tarjeta.' }
    [byte[]]$d=New-Object byte[] ($clusters*$page*$ppc)
    $i=0; $j=0; while($i+$page -le $b.Length -and $j+$page -le $d.Length) { [Array]::Copy($b,$i,$d,$j,$page); $i+=$stride; $j+=$page }
    $cs = $page * $ppc
    $fat = [Collections.Generic.List[uint32]]::new()
    # La cabecera apunta a bloques de índices, que a su vez apuntan a la FAT.
    for ($x = 0; $x -lt 32 -and $fat.Count -lt $clusters; $x++) {
        $indexBlock = U32LE $d (80 + 4 * $x)
        if ($indexBlock -eq [uint32]::MaxValue) { break }
        if ($indexBlock -ge $clusters) { throw 'La tabla de índices de la tarjeta está dañada.' }
        for ($k = 0; $k -lt ($cs / 4) -and $fat.Count -lt $clusters; $k++) {
            $fatBlock = U32LE $d ([int]$indexBlock * $cs + 4 * $k)
            if ($fatBlock -eq [uint32]::MaxValue) { break }
            if ($fatBlock -ge $clusters) { throw 'La tabla de archivos de la tarjeta está dañada.' }
            for ($entry = 0; $entry -lt ($cs / 4); $entry++) {
                $fat.Add((U32LE $d ([int]$fatBlock * $cs + 4 * $entry)))
            }
        }
    }
    $clusterReader = { param([int]$n) if($n -lt 0 -or $n -ge $clusters){throw 'Bloque de tarjeta fuera de rango.'}; $r=New-Object byte[] $cs; [Array]::Copy($d,$n*$cs,$r,0,$cs); return ,$r }.GetNewClosure()
    $chainReader = { param([int]$n) $seen=[Collections.Generic.HashSet[int]]::new();$out=[IO.MemoryStream]::new();$cur=$n
        while($cur -ne 0x7fffffff){ if($cur -lt 0 -or $cur -ge $fat.Count -or !$seen.Add($cur)){throw 'La cadena de bloques de la tarjeta está dañada.'}; [byte[]]$chunk=& $clusterReader ($cur+$alloc);$out.Write($chunk,0,$chunk.Length);$next=$fat[$cur];if(($next -band [uint32]2147483648) -eq 0){throw 'La cadena de bloques de la tarjeta está incompleta.'};$cur=[int]($next -band 0x7fffffff) };$result=$out.ToArray();$out.Dispose();return ,$result
    }.GetNewClosure()
    $found=[Collections.Generic.List[object]]::new()
    $walk = $null
    $walk = { param([int]$cl,[string]$parent,[int]$count,$walker)
        [byte[]]$data=& $chainReader $cl; $nEntries=if($count -ge 0){$count}else{[int](U32LE $data 4)};if($nEntries -gt 1000){throw 'Un directorio de la tarjeta no es válido.'}
        for($n=0;$n -lt $nEntries;$n++){ $off=$n*512;if($off+512 -gt $data.Length){break};$mode=U16LE $data $off;if(($mode -band 0x8000) -eq 0){continue};$name=[Text.Encoding]::ASCII.GetString($data,$off+64,32).Split([char]0)[0];if($name -eq '.' -or $name -eq '..'){continue};$size=U32LE $data ($off+4);$start=U32LE $data ($off+16);if($start -gt [int]::MaxValue){continue};$rel=if($parent){$parent+'/'+$name}else{$name}
            if(($mode -band 0x20) -ne 0){ & $walker ([int]$start) $rel ([int]$size) $walker }
            elseif(($mode -band 0x10) -ne 0 -and $name -match '^BESLES-54841-C[1-2]$'){[byte[]]$content=& $chainReader ([int]$start);if($size -lt $content.Length){[Array]::Resize([ref]$content,[int]$size)};$display='';if($content.Length -ge 52){$display=[Text.Encoding]::ASCII.GetString($content,20,32).Split([char]0)[0]};$found.Add([pscustomobject]@{Path=$rel; Name=$name; Display=$display; Content=$content})}
        }
    }.GetNewClosure()
    & $walk $root '' -1 $walk
    return $found.ToArray()
}
function Refresh-PortSaves {
    $script:portSaves=@()
    if(!(Test-Path -LiteralPath $script:portRoot -PathType Container)){return}
    for($i=1;$i -le 5;$i++){ $name="CrashOTT GameSlot $i";$file=Join-Path (Join-Path $script:portRoot $name) $name;$header=Join-Path $script:portRoot ($name+'.header');if((Test-Path -LiteralPath $file) -and (Test-Path -LiteralPath $header)){try{[byte[]]$t=[IO.File]::ReadAllBytes($file);if($t.Length -eq 1509 -and (U32BE $t 0) -eq 1509 -and (U32BE $t 64) -eq 83 -and (BytesEqual $t 60 $t 1128 4)){$script:portSaves+=,[pscustomobject]@{Slot=$i;Data=$file;Header=$header}}}catch{}} }
}
function Convert-Save([byte[]]$s,[byte[]]$template,[byte[]]$header,[int]$slot) {
    if($s.Length -ne 1617 -or (U32LE $s 8) -ne 0x600 -or !(BytesEqual $s 60 ([byte[]](0x55,0,0,0)) 0 4) -or !(BytesEqual $s 56 $s 1104 4)){throw 'La partida no coincide con Crash of the Titans PS2 europeo SLES-54841, versión 85.'}
    if($template.Length -ne 1509 -or (U32BE $template 0) -ne 1509 -or (U32BE $template 64) -ne 83 -or !(BytesEqual $template 60 $template 1128 4)){throw 'No se reconoció el guardado de referencia del port.'}
    $name=[Text.Encoding]::ASCII.GetString($s,20,32).Split([char]0)[0];if($name -notmatch '^[A-Za-z0-9]{1,5}$'){throw 'El nombre de la partida no es compatible.'}
    [byte[]]$t=$template.Clone()
    $t[16]=$s[13];$t[17]=$s[12];[Array]::Copy($s,14,$t,18,6);[Array]::Clear($t,24,32);[Array]::Copy([Text.Encoding]::ASCII.GetBytes($name),0,$t,24,$name.Length)
    for($i=0;$i -lt 4;$i++){$t[56+$i]=$s[55-$i];$t[60+$i]=$s[59-$i];$t[1128+$i]=$s[59-$i]}
    foreach($region in @(@(136,1020,132),@(1108,1424,1132),@(1428,1484,1452))){for($i=$region[0];$i -lt $region[1];$i+=4){for($j=0;$j -lt 4;$j++){$t[$region[2]+$i-$region[0]+$j]=$s[$i+3-$j]}}}
    # Restablece el estado temporal que puede bloquear a Crash al cargar una partida PS2.
    [Array]::Clear($t, 932, 4)
    if($header.Length -ne 308 -or (U32BE $header 0) -ne 1 -or (U32BE $header 4) -ne 1){throw 'No se reconoció la cabecera del guardado de referencia.'}
    [byte[]]$newHeader=New-Object byte[] 308;[Array]::Copy($header,0,$newHeader,0,8);[byte[]]$display=[Text.Encoding]::BigEndianUnicode.GetBytes("Slot: $slot  Name: $name");[Array]::Copy($display,0,$newHeader,8,$display.Length);$filename=[Text.Encoding]::ASCII.GetBytes("CrashOTT GameSlot $slot");[Array]::Copy($filename,0,$newHeader,264,$filename.Length)
    return [pscustomobject]@{Data=$t;Header=$newHeader;Name=$name}
}

$form=New-Object Windows.Forms.Form;$form.Text='Conversor de partidas — Crash of the Titans';$form.StartPosition='CenterScreen';$form.Size=New-Object Drawing.Size(800,590);$form.MinimumSize=New-Object Drawing.Size(800,590);$form.Font=New-Object Drawing.Font('Segoe UI',10);$form.AutoScroll=$true
$layout=New-Object Windows.Forms.TableLayoutPanel;$layout.Dock='Fill';$layout.Padding=New-Object Windows.Forms.Padding(22);$layout.ColumnCount=1;$layout.RowCount=10;$layout.AutoSize=$false;$form.Controls.Add($layout)
function Add-Text([string]$text,[bool]$bold=$false){$l=New-Object Windows.Forms.Label;$l.Text=$text;$l.AutoSize=$true;$l.Padding=New-Object Windows.Forms.Padding(0,8,0,3);if($bold){$l.Font=New-Object Drawing.Font('Segoe UI',10,[Drawing.FontStyle]::Bold)};$layout.Controls.Add($l);return $l}
Add-Text 'Convierte una partida de PS2 para usarla en CrashRecomp.' $true | Out-Null
Add-Text 'No requiere Python. Lee la tarjeta original y crea una copia convertida.' | Out-Null
Add-Text '1. Selecciona tu tarjeta virtual de PS2 (.ps2)' $true | Out-Null
$cardRow=New-Object Windows.Forms.FlowLayoutPanel;$cardRow.AutoSize=$true;$cardRow.WrapContents=$false;$layout.Controls.Add($cardRow)
$cardBox=New-Object Windows.Forms.TextBox;$cardBox.ReadOnly=$true;$cardBox.Width=510;$cardRow.Controls.Add($cardBox)
$cardBtn=New-Object Windows.Forms.Button;$cardBtn.Text='Elegir tarjeta…';$cardBtn.AutoSize=$true;$cardRow.Controls.Add($cardBtn)
Add-Text '2. Elige la partida encontrada en la tarjeta' $true | Out-Null
$saveBox=New-Object Windows.Forms.ComboBox;$saveBox.DropDownStyle='DropDownList';$saveBox.Width=700;$layout.Controls.Add($saveBox)
Add-Text '3. Carpeta de guardados del port CrashRecomp' $true | Out-Null
$rootRow=New-Object Windows.Forms.FlowLayoutPanel;$rootRow.AutoSize=$true;$rootRow.WrapContents=$false;$layout.Controls.Add($rootRow)
$rootBox=New-Object Windows.Forms.TextBox;$rootBox.Width=510;$rootBox.Text=$script:portRoot;$rootRow.Controls.Add($rootBox)
$rootBtn=New-Object Windows.Forms.Button;$rootBtn.Text='Buscar…';$rootBtn.AutoSize=$true;$rootRow.Controls.Add($rootBtn)
Add-Text '4. Ranura libre donde guardar la partida convertida' $true | Out-Null
$slotBox=New-Object Windows.Forms.ComboBox;$slotBox.DropDownStyle='DropDownList';$slotBox.Width=180;$layout.Controls.Add($slotBox)
$bottom=New-Object Windows.Forms.FlowLayoutPanel;$bottom.AutoSize=$true;$bottom.WrapContents=$true;$layout.Controls.Add($bottom)
$convertBtn=New-Object Windows.Forms.Button;$convertBtn.Text='Convertir y guardar';$convertBtn.AutoSize=$true;$convertBtn.Enabled=$false;$bottom.Controls.Add($convertBtn)
$status=New-Object Windows.Forms.Label;$status.AutoSize=$true;$status.MaximumSize=New-Object Drawing.Size(690,0);$status.Padding=New-Object Windows.Forms.Padding(12,6,0,0);$status.Text='Compatible con Crash of the Titans PS2 europeo SLES-54841, versión 85.';$bottom.Controls.Add($status)
function Update-Ready {$convertBtn.Enabled=($script:saves.Count -gt 0 -and $saveBox.SelectedIndex -ge 0 -and $script:portSaves.Count -gt 0 -and $slotBox.SelectedIndex -ge 0)}
function Refresh-Slots {Refresh-PortSaves;$slotBox.Items.Clear();$free=@(1..5|Where-Object{$_ -notin @($script:portSaves|ForEach-Object Slot)});if($free.Count -eq 0){$free=1..5};foreach($n in $free){[void]$slotBox.Items.Add([string]$n)};if($slotBox.Items.Count){$slotBox.SelectedIndex=0};Update-Ready}
if(Test-Path -LiteralPath $script:portRoot){Refresh-Slots}
$cardBtn.Add_Click({$dlg=New-Object Windows.Forms.OpenFileDialog;$dlg.Title='Selecciona tu tarjeta virtual de PS2';$dlg.Filter='Tarjetas de memoria PS2 (*.ps2)|*.ps2|Todos los archivos (*.*)|*.*';if($dlg.ShowDialog($form) -eq 'OK'){try{$script:saves=@(Read-PS2Saves $dlg.FileName);if(!$script:saves.Count){[Windows.Forms.MessageBox]::Show($form,'No se encontró una partida BESLES-54841-C1 o C2.','Partida no encontrada','OK','Information')|Out-Null;return};$script:cardPath=$dlg.FileName;$cardBox.Text=$dlg.FileName;$saveBox.Items.Clear();foreach($s in $script:saves){[void]$saveBox.Items.Add("$($s.Name) — $($s.Display)")};$saveBox.SelectedIndex=0;$status.Text="Se encontraron $($script:saves.Count) partida(s) de Crash of the Titans.";Update-Ready}catch{[Windows.Forms.MessageBox]::Show($form,"No se pudo leer la tarjeta.`r`n`r`n$($_.Exception.Message)",'Conversor COTT','OK','Error')|Out-Null}}})
$rootBtn.Add_Click({$dlg=New-Object Windows.Forms.FolderBrowserDialog;$dlg.Description='Elige la carpeta con CrashOTT GameSlot 1, 2, etc. Normalmente termina en userdata\content\B13EBABEBABEBABE\565507E4\00000001';$dlg.ShowNewFolderButton=$false;if(Test-Path -LiteralPath $script:portRoot){$dlg.SelectedPath=$script:portRoot};if($dlg.ShowDialog($form) -eq 'OK'){$script:portRoot=$dlg.SelectedPath;$rootBox.Text=$script:portRoot;Refresh-Slots}})
$saveBox.Add_SelectedIndexChanged({Update-Ready});$slotBox.Add_SelectedIndexChanged({Update-Ready})
$convertBtn.Add_Click({try{if(!(Test-Path -LiteralPath $script:portRoot -PathType Container)){throw 'Elige la carpeta de guardados del port.'};Refresh-PortSaves;if(!$script:portSaves.Count){throw 'No encontré un guardado válido del port. Ejecuta CrashRecomp y crea al menos una partida guardada.'};$slot=[int]$slotBox.SelectedItem;$dest=Join-Path $script:portRoot "CrashOTT GameSlot $slot";$header=Join-Path $script:portRoot "CrashOTT GameSlot $slot.header";$source=$script:saves[$saveBox.SelectedIndex];$template=$script:portSaves[0];$result=Convert-Save $source.Content ([IO.File]::ReadAllBytes($template.Data)) ([IO.File]::ReadAllBytes($template.Header)) $slot;if((Test-Path -LiteralPath $dest) -or (Test-Path -LiteralPath $header)){$answer=[Windows.Forms.MessageBox]::Show($form,"La ranura $slot ya tiene datos. Si continúas, haré una copia de seguridad antes de reemplazarla. ¿Continuar?",'Confirmar reemplazo','YesNo','Warning');if($answer -ne 'Yes'){return};$backup=$dest+' - copia de seguridad '+(Get-Date -Format 'yyyyMMdd-HHmmss');if(Test-Path -LiteralPath $dest){Move-Item -LiteralPath $dest -Destination $backup -ErrorAction Stop};if(Test-Path -LiteralPath $header){Copy-Item -LiteralPath $header -Destination ($backup+'.header') -ErrorAction Stop}};$slotName="CrashOTT GameSlot $slot";[void](New-Item -ItemType Directory -Force -Path $dest -ErrorAction Stop);[IO.File]::WriteAllBytes((Join-Path $dest $slotName),$result.Data);[IO.File]::WriteAllBytes((Join-Path $script:portRoot ($slotName+'.header')),$result.Header);[Windows.Forms.MessageBox]::Show($form,"¡Listo! La partida $($result.Name) quedó en la ranura $slot. Abre CrashRecomp y elige Cargar partida.",'Conversión completada','OK','Information')|Out-Null;Refresh-Slots}catch{[Windows.Forms.MessageBox]::Show($form,"No se pudo convertir la partida.`r`n`r`n$($_.Exception.Message)",'Conversor COTT','OK','Error')|Out-Null}})
[void]$form.ShowDialog()
