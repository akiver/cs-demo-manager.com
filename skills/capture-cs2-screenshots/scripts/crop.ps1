# Cuts a rectangle out of an image and saves it as a PNG.
# Usage: crop.ps1 -Source <image> -Destination <image.png> -X <left> -Y <top> -Width <pixels> -Height <pixels>
param(
    [Parameter(Mandatory = $true)][string]$Source,
    [Parameter(Mandatory = $true)][string]$Destination,
    [Parameter(Mandatory = $true)][int]$X,
    [Parameter(Mandatory = $true)][int]$Y,
    [Parameter(Mandatory = $true)][int]$Width,
    [Parameter(Mandatory = $true)][int]$Height
)

Add-Type -AssemblyName System.Drawing

$image = [System.Drawing.Bitmap]::FromFile($Source)
try {
    $area = New-Object System.Drawing.Rectangle($X, $Y, $Width, $Height)
    $crop = $image.Clone($area, $image.PixelFormat)
    try {
        $crop.Save($Destination, [System.Drawing.Imaging.ImageFormat]::Png)
        Write-Output "saved $Destination ${Width}x${Height} from $($image.Width)x$($image.Height)"
    }
    finally {
        $crop.Dispose()
    }
}
finally {
    $image.Dispose()
}
