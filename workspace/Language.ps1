# Each plugin-owned label has its Chinese source text as the resource key.
# User-entered names and text coming from Lightroom bypass this dictionary.
$script:UiEnglish=Import-LocalizedData -BaseDirectory $PSScriptRoot -FileName 'English.psd1' -UICulture en-US
$script:UiLanguage=$null
$script:UiResources=$null

function Set-UiLanguage([string]$Language) {
    if ($script:UiLanguage -ceq $Language) { return }
    $script:UiLanguage=$Language
    $resources=New-Object Windows.ResourceDictionary
    foreach ($key in $script:UiEnglish.Keys) {
        $resources["ui.$key"]=Get-UiText $key
    }
    $merged=$script:UiScope.Resources.MergedDictionaries
    if ($script:UiResources) { $merged[$merged.IndexOf($script:UiResources)]=$resources }
    else { $merged.Add($resources) }
    $script:UiResources=$resources
}

function Get-UiText([string]$Source, [string]$Language=$script:UiLanguage) {
    if ($Language -eq 'en' -and $script:UiEnglish.ContainsKey($Source)) {
        return $script:UiEnglish[$Source]
    }
    return $Source
}

function Set-UiLabel($Element, [Windows.DependencyProperty]$Property, [string]$Source) {
    if ($script:UiResources -and $script:UiEnglish.ContainsKey($Source)) {
        $Element.SetResourceReference($Property,"ui.$Source")
    } else {
        $Element.SetValue($Property,$Source)
    }
}
