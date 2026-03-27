<#
.SYNOPSIS
    UpdateAgentZip.ps1

.DESCRIPTION
    This script updates Copilot Builder Agents and offers to replace the main parameters, so that the
    Agent can be imported as an organizational agent or disributed over multiple organizations.

    This script is offered by miosu Oy - https://www.miosu.fi.
    Use at your own risk. There is no liability to miosu.

.PARAMETER Path
    The full path to the input ZIP file. Output is written next to the input with '-v2' suffix.

.PARAMETER DeveloperName
    Optional: new developer.name value in manifest.json. If omitted, interactive prompt is shown.

.PARAMETER WebsiteUrl
    Optional: new developer.websiteUrl value in manifest.json. If omitted, interactive prompt is shown.

.PARAMETER PrivacyUrl
    Optional: new developer.privacyUrl value in manifest.json. If omitted, interactive prompt is shown.

.PARAMETER TermsOfUseUrl
    Optional: new developer.termsOfUseUrl value in manifest.json. If omitted, interactive prompt is shown.
#>

param (
    [Parameter(Mandatory = $true)]
    [string]$Path,
    [string]$DeveloperName,
    [string]$WebsiteUrl,
    [string]$PrivacyUrl,
    [string]$TermsOfUseUrl
)

# Function to recursively prompt for nested URL properties
function Update-NestedUrlProperties {
    param (
        [object]$Object,
        [string]$Path = ""
    )

    if ($null -eq $Object) { return }

    if ($Object -is [System.Collections.IEnumerable] -and -not ($Object -is [string])) {
        $index = 0
        foreach ($item in $Object) {
            $itemPath = if ($Path) { "$Path[$index]" } else { "[$index]" }
            Update-NestedUrlProperties -Object $item -Path $itemPath
            $index++
        }
        return
    }

    if ($Object -is [System.Management.Automation.PSCustomObject] -or $Object -is [hashtable]) {
        foreach ($property in $Object.PSObject.Properties) {
            $currentPath = if ($Path) { "$Path.$($property.Name)" } else { $property.Name }
            $value = $property.Value

            if ($value -is [System.Management.Automation.PSCustomObject] -or $value -is [hashtable] -or ($value -is [System.Collections.IEnumerable] -and -not ($value -is [string]))) {
                Update-NestedUrlProperties -Object $value -Path $currentPath
                continue
            }

            if ($property.Name.ToLower().Contains('url')) {
                $existingValue = $value
                Write-Host "Property: $currentPath"
                Write-Host "Existing value: $existingValue"
                $newValue = Read-Host "Enter new value (press Enter to keep existing)"
                if ($newValue) {
                    $Object.$($property.Name) = $newValue
                }
            }
        }
    }
}

# Extract the zip
$tempDir = [System.IO.Path]::GetTempPath() + [System.Guid]::NewGuid().ToString()
Expand-Archive -Path $Path -DestinationPath $tempDir

# Process manifest.json
$manifestPath = Join-Path $tempDir "manifest.json"
if (Test-Path $manifestPath) {
    $manifest = Get-Content $manifestPath | ConvertFrom-Json

    # Handle specific properties
    $properties = @(
        @{Name="developer.name"; Param=$DeveloperName},
        @{Name="developer.websiteUrl"; Param=$WebsiteUrl},
        @{Name="developer.privacyUrl"; Param=$PrivacyUrl},
        @{Name="developer.termsOfUseUrl"; Param=$TermsOfUseUrl}
    )
    foreach ($prop in $properties) {
        $parts = $prop.Name -split '\.'
        $current = $manifest
        for ($i = 0; $i -lt $parts.Length - 1; $i++) {
            $current = $current.($parts[$i])
        }
        $existingValue = $current.($parts[-1])
        if ($prop.Param) {
            $current.($parts[-1]) = $prop.Param
        } else {
            Write-Host "Property: $($prop.Name)"
            Write-Host "Existing value: $existingValue"
            $newValue = Read-Host "Enter new value (press Enter to keep existing)"
            if ($newValue) {
                $current.($parts[-1]) = $newValue
            }
        }
    }

    $manifest | ConvertTo-Json -Depth 10 | Set-Content $manifestPath
}

# Process declarativeAgent_0.json
$agentPath = Join-Path $tempDir "declarativeAgent_0.json"
if (Test-Path $agentPath) {
    $agent = Get-Content $agentPath | ConvertFrom-Json

    Update-NestedUrlProperties -Object $agent -Path ""

    $agent | ConvertTo-Json -Depth 10 | Set-Content $agentPath
}

# Recreate the zip
$destinationPath = [System.IO.Path]::Combine(
    [System.IO.Path]::GetDirectoryName($Path),
    [System.IO.Path]::GetFileNameWithoutExtension($Path) + "-v2" + [System.IO.Path]::GetExtension($Path)
)

Compress-Archive -Path "$tempDir\*" -DestinationPath $destinationPath -Force

# Clean up temp dir
Remove-Item $tempDir -Recurse -Force

Write-Host "Updates Agent file created. Output: $destinationPath"