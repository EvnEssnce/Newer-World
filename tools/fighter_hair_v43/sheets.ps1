param([Parameter(Mandatory)][string]$Folder)
Add-Type -AssemblyName System.Drawing
$Folder=(Resolve-Path $Folder).Path
$names=@('Front','Three-quarter','Profile','Above','Rear','Full figure','Below')
function New-HairSheet($state,$angles,$stem,$versions) {
    $size=540
    $width=$angles.Count*($size+4)+136
    $bmp=[Drawing.Bitmap]::new($width,1200)
    $g=[Drawing.Graphics]::FromImage($bmp)
    $g.Clear([Drawing.Color]::FromArgb(17,25,36))
    $g.InterpolationMode='HighQualityBicubic'
    $g.TextRenderingHint='AntiAliasGridFit'
    $gold=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(244,199,122))
    $small=[Drawing.Font]::new('Segoe UI',15,[Drawing.FontStyle]::Regular)
    $large=[Drawing.Font]::new('Segoe UI Semibold',22)
    $g.DrawString('FEMALE FIGHTER    /    HAIR STUDY', $large, [Drawing.Brushes]::White, 18, 10)
    $g.DrawString(('CREST  '+$state.ToUpper()),$large,$gold,($width-214),10)
    for($i=0;$i -lt $angles.Count;$i++) {
        $a=$angles[$i]
        $x=128+($size+4)*$i
        $g.DrawString($names[$a],$small,[Drawing.Brushes]::LightSteelBlue,$x,60)
        for($r=0;$r -lt 2;$r++){
            $y=98+($size+5)*$r
            $v=$versions[$r]
            $tag=@{Before='v4.2';After='v4.3';LOD='v4.3'}[$v]
            $sub=@{Before='Before';After='After';LOD='Far'}[$v]
            if($stem -eq 'Distance' -and $r -eq 0){$sub='Near'}
            $g.DrawString($tag,$large,$gold,18,($y+220))
            $g.DrawString($sub,$small,[Drawing.Brushes]::White,20,($y+264))
            $image=[Drawing.Image]::FromFile((Join-Path $Folder "frames/${v}_${state}_$a.png"))
            $g.DrawImage($image,$x,$y,$size,$size)
            $image.Dispose()
        }
    }
    $bmp.Save((Join-Path $Folder "${stem}-$state.png"),[Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()
    $large.Dispose()
    $small.Dispose()
    $gold.Dispose()
}
foreach($s in 'on','off'){
    New-HairSheet $s @(0,1,2) 'Crest' @('Before','After')
    New-HairSheet $s @(3,4,6,5) 'Angles' @('Before','After')
    New-HairSheet $s @(1,2,4) 'Distance' @('After','LOD')
}
