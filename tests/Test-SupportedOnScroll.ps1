param(
    [Parameter(Mandatory = $true)]
    [string] $AssemblyPath
)

# Run against the compiled Windows Forms dialog without loading or saving a policy.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class EditControlProbe
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowLong(IntPtr window, int index);
}
"@

$app = [Reflection.Assembly]::LoadFrom((Resolve-Path -LiteralPath $AssemblyPath).Path)
$form = [Activator]::CreateInstance($app.GetType('PolicyPlus.EditSetting', $true))
try {
    $matches = $form.Controls.Find('SupportedTextbox', $true)
    if ($matches.Count -ne 1) { throw 'Supported on text box not found' }
    $field = [System.Windows.Forms.TextBox] $matches[0]
    if (!$field.Multiline -or !$field.ReadOnly -or !$field.WordWrap) {
        throw 'Supported on text must remain read-only and wrapped'
    }

    $field.Text = ('Long supported platform description. ' * 20)
    $window = $field.Handle
    $zero = [IntPtr]::Zero
    # EM_GETLINECOUNT includes display lines created by the native word wrap.
    $lines = [EditControlProbe]::SendMessage($window, 0xBA, $zero, $zero).ToInt32()
    if ($lines -le 3) { throw "Expected the fixture to overflow; found only $lines lines" }

    $style = [EditControlProbe]::GetWindowLong($window, -16)  # GWL_STYLE
    if (($style -band 0x00200000) -eq 0) { throw 'Expected a native vertical scrollbar (WS_VSCROLL)' }
    if (($style -band 0x00100000) -ne 0) { throw 'An unwanted horizontal scrollbar disables word wrap' }

    # EM_LINESCROLL and EM_GETFIRSTVISIBLELINE verify that the lower text can be reached.
    [void] [EditControlProbe]::SendMessage($window, 0xB6, $zero, [IntPtr] 4)
    $first = [EditControlProbe]::SendMessage($window, 0xCE, $zero, $zero).ToInt32()
    if ($first -le 0) { throw 'The native edit control did not scroll' }
    Write-Output "Supported on scroll test passed ($lines wrapped lines; scrolled to line $first)."
}
finally {
    $form.Dispose()
}
