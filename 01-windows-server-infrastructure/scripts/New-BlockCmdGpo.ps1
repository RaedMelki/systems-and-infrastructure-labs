<#
.SYNOPSIS
    Creates and links the "Block CMD Access" GPO (Prevent access to the command prompt).
.DESCRIPTION
    STATUS: Reconstructed. The lab report shows the GPO "Block CMD Access" with the
    setting "Prevent access to the command prompt" enabled, and a client where cmd.exe
    is blocked. It was set in the Group Policy Management Editor. The registry value
    behind that setting is HKCU\Software\Policies\Microsoft\Windows\System\DisableCMD:
    1 = block cmd.exe and .cmd/.bat scripts, 2 = block cmd.exe but allow scripts.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$GpoName = 'Block CMD Access',
    [Parameter(Mandatory)][string]$TargetOu,   # e.g. OU=Users-Lab,DC=mydomain,DC=local
    [ValidateSet(1, 2)][int]$DisableCmd = 2     # 2 keeps logon scripts working
)
$ErrorActionPreference = 'Stop'

$gpo = Get-GPO -Name $GpoName -ErrorAction SilentlyContinue
if (-not $gpo -and $PSCmdlet.ShouldProcess($GpoName, 'Create GPO')) {
    $gpo = New-GPO -Name $GpoName -Comment 'Prevent access to the command prompt'
}
if ($PSCmdlet.ShouldProcess($GpoName, "Set DisableCMD=$DisableCmd")) {
    Set-GPRegistryValue -Name $GpoName -Key 'HKCU\Software\Policies\Microsoft\Windows\System' `
        -ValueName 'DisableCMD' -Type DWord -Value $DisableCmd | Out-Null
}
if ($PSCmdlet.ShouldProcess($TargetOu, "Link $GpoName")) {
    $linked = (Get-GPInheritance -Target $TargetOu).GpoLinks | Where-Object DisplayName -EQ $GpoName
    if (-not $linked) { New-GPLink -Name $GpoName -Target $TargetOu -LinkEnabled Yes | Out-Null }
}
