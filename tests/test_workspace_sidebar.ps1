$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$testFolder = Join-Path $project ('.runtime/sidebar-test-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($testFolder)
$testStatePath = Join-Path $testFolder 'state.json'
$testSnapshot = Join-Path $testFolder 'window.png'
try {
    $fixture = @{
        photoId='42'; fileName='test.tif'; index=1; total=1; canEdit=$true; canExport=$true
        filmItems=@(@{value='stock';title='Film';channel='color';type='negative'})
        paperItems=@(@{value='paper';title='Paper';channel='color'})
        recipe=@{film='stock';paper='paper';mode='full';options=@{};printing=@{paperMargin=.035;paperBorder='warm'}}
        export=@{}; inspection=@{enabled=$false;zoom='fit';mode='after';divider=50;x=50;y=50}
    }
    [IO.File]::WriteAllText($testStatePath,($fixture | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
    . (Join-Path $project 'workspace/Main.ps1') -Session $testFolder -SnapshotState $testStatePath -SnapshotPath $testSnapshot
    # WPF coerces IsDropDownOpen to false until the control is loaded.
    $parameters=[Windows.Interop.HwndSourceParameters]::new('Spektrafilm sidebar test')
    $parameters.WindowStyle=-2147483648
    $parameters.SetPosition(-30000,-30000)
    $parameters.SetSize(1220,780)
    $testSource=[Windows.Interop.HwndSource]::new($parameters)
    $testSource.RootVisual=$root
    $dispatcher=[Windows.Threading.Dispatcher]::CurrentDispatcher
    $dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Loaded)
    $script:QaMode=$false
    $script:Actions=[Collections.ArrayList]::new()
    function Send-WorkspaceAction($kind,$payload) {
        [void]$script:Actions.Add(@{kind=$kind;payload=$payload.Clone()})
        return $script:Actions.Count
    }
    function Click-Control($button) {
        $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    function Wait-SwatchDispatcher {
        $frame=[Windows.Threading.DispatcherFrame]::new()
        $tick=[Windows.Threading.DispatcherTimer]::new()
        $tick.Interval=[TimeSpan]::FromMilliseconds(160)
        $tick.Add_Tick({ $frame.Continue=$false }.GetNewClosure())
        $tick.Start()
        try { [Windows.Threading.Dispatcher]::PushFrame($frame) } finally { $tick.Stop() }
    }
    $borderField=$script:Fields | Where-Object key -eq 'paperBorder'
    $box=$borderField.control
    $box.ApplyTemplate() | Out-Null
    $box.IsDropDownOpen=$true
    $root.UpdateLayout()
    $choices=$box.Template.FindName('Choices',$box)
    if (!$choices -or $choices.Visibility -ne 'Visible' -or !$controls.Rail.IsAncestorOf($choices)) {
        throw 'Paper options did not expand inside the existing sidebar.'
    }
    Select-Value $box 'black'
    if ($script:Actions[-1].payload.value -ne 'black' -or $script:Actions[-1].payload.photoId -ne '42') {
        throw 'Paper selection did not target the displayed photo.'
    }
    $box.IsDropDownOpen=$false
    $marginField=$script:Fields | Where-Object key -eq 'paperMargin'
    if ([Math]::Abs($marginField.control.Value-3.5) -gt .000001) { throw 'Paper fraction did not appear as a percentage.' }
    $marginField.control.Value=7.5; Flush-Ranges $true
    if (!$script:Actions[-1].payload.draft) { throw 'Drag did not request a draft.' }
    Flush-Ranges
    if ($script:Actions[-1].payload.draft) { throw 'Settled slider did not request a full preview.' }
    if ($script:Actions[-1].payload.value -ne .075) { throw 'Paper percentage did not round trip to the renderer.' }
    Click-Control $controls.Split
    if (!$script:Actions[-1].payload.enabled -or $controls.DividerRow.Visibility -ne 'Visible' -or
        !$controls.Rail.IsAncestorOf($controls.DividerRow)) { throw 'Comparison settings escaped the sidebar.' }
    Click-Control $controls.Loupe
    Click-Control $controls.Histogram
    Click-Control $controls.After
    $action=$script:Actions[-1]
    if ($action.kind -ne 'inspect' -or $action.payload.enabled -or $action.payload.zoom -ne 'fit' -or
        $controls.HistogramPanel.Visibility -ne 'Collapsed') { throw 'Finished print did not restore the framed overview.' }
    $fixture.preview=Join-Path $project 'Spektrafilm.lrplugin/preview/640x384.png'
    $fixture.canPin=$true
    Apply-WorkspaceState $fixture
    Click-Control $controls.Pin
    $original=$controls.ReferenceImage.Source
    if (!$original -or $controls.CompareTools.Visibility -ne 'Visible') { throw 'Cannot pin the finished photo.' }
    $fixture.preview=Join-Path $project 'Spektrafilm.lrplugin/preview/832x468.png'
    Apply-WorkspaceState $fixture
    $controls.ComparePosition.Value=0
    if ($controls.ReferenceLayer.Clip.Rect.Width -ne 0 -or $controls.ReferenceImage.Source -ne $original -or
        $controls.Preview.Source -eq $original) { throw 'Adjusting B changed A or failed to move the divider.' }
    $fixture.photoId='43';$fixture.canPin=$false
    $fixture.filmPresets=@('暖彩')
    Apply-WorkspaceState $fixture
    if ($controls.ReferenceImage.Source -or $controls.Pin.IsEnabled) { throw 'Stale reference survived navigation.' }
    $section=$script:FilmPresetName.Parent.Parent
    $script:FilmPresetName.Text='暖彩'
    Click-Control ($section.Children | Where-Object Content -eq '保存当前配方（同名更新）')
    if ($script:Actions[-1].kind -ne 'filmPreset' -or $script:Actions[-1].payload.operation -ne 'save') {
        throw 'Film preset save button did not dispatch.'
    }
    Select-Value $script:FilmPresetBox '暖彩'
    $applyRow=$section.Children[1]
    Click-Control ($applyRow.Children | Where-Object Tag -eq 'selection')
    if ($script:Actions[-1].payload.operation -ne 'selection' -or $script:Actions[-1].payload.name -ne '暖彩') {
        throw 'Film preset selection action did not target the chosen preset.'
    }
    $fixture.recipe.printing.paperLayout='instant'
    $fixture.recipe.printing.watermark='text'
    Apply-WorkspaceState $fixture
    foreach ($key in @('captionFont','watermarkFont')) {
        $field=$script:Fields | Where-Object key -eq $key
        if (!$field.control.IsEnabled -or $field.control.Items.Count -lt 2) { throw "No installed font choices for $key" }
        $field.control.SelectedIndex=1
        if ($script:Actions[-1].payload.key -ne $key) { throw "Font selection did not update $key" }
    }
    $fixture.recipe.printing.watermark='png'
    Apply-WorkspaceState $fixture
    if (!($script:Fields | Where-Object key -eq 'watermarkPng').control.IsEnabled) { throw 'PNG watermark path disabled' }
    $fixture.swatchRevision=4
    $fixture.filmItems=@(1..24 | ForEach-Object { @{value="stock$_";title="Film $_";channel='color';type='negative'} })
    $fixture.recipe.film='stock1'
    Apply-WorkspaceState $fixture
    $count=$script:Actions.Count
    Sync-VisibleSwatches
    if ($script:Actions.Count -ne $count) { throw 'Closed sample browsers requested renders.' }
    Click-Control $script:SwatchButtons.film
    $root.UpdateLayout()
    $script:SwatchGrid.Children[0].BringIntoView()
    $root.UpdateLayout()
    Wait-SwatchDispatcher
    $request=$script:Actions | Where-Object kind -eq swatches | Select-Object -Last 1
    if ($request.kind -ne 'swatches' -or $request.payload.photoId -ne '43' -or $request.payload.revision -ne 4 -or
        $request.payload.ids.Count -eq 0 -or $request.payload.ids.Count -ge 24 -or
        $request.payload.ids -notcontains 'stock1') {
        throw ("Expected visible film cards. Request={0} Visible={1} Viewport={2} Cards={3}" -f
            ($request | ConvertTo-Json -Compress),$script:SwatchGrid.IsVisible,$controls.RailScroll.ViewportHeight,$script:SwatchGrid.Children.Count)
    }
    $count=$script:Actions.Count
    $fixture.swatches=@{film=@{stock1=$fixture.preview}}
    Apply-WorkspaceState $fixture
    Sync-VisibleSwatches
    $card=$script:SwatchGrid.Children[0]
    if (!$card.Tag.image.Source -or $card.Tag.status.Visibility -ne 'Collapsed' -or $script:Actions.Count -ne $count) {
        throw 'A finished sample failed to display or caused a render loop.'
    }
    Click-Control $card
    $edit=$script:Actions[-1]
    if ($edit.kind -ne 'edit' -or $edit.payload.key -ne 'film' -or !$edit.payload.swatch -or
        $edit.payload.revision -ne 4 -or $edit.payload.value -ne 'stock1') { throw 'Sample did not apply a versioned stock edit.' }
    $script:SwatchGrid.Children[18].BringIntoView()
    $root.UpdateLayout()
    Sync-VisibleSwatches
    if ($script:Actions[-1].kind -ne 'swatches' -or !$script:Actions[-1].payload.ids.Count -or
        $script:Actions[-1].payload.ids -contains 'stock1') { throw 'Scrolling did not replace the visible sample set.' }
    $fixture.photoId='44'; $fixture.swatchRevision=5; $fixture.swatches=@{}
    Apply-WorkspaceState $fixture
    if ($card.Tag.image.Source) { throw 'Switching photos retained another photo on a sample card.' }
    Click-Control $script:SwatchButtons.paper
    $root.UpdateLayout()
    $script:SwatchGrid.Children[0].BringIntoView()
    $root.UpdateLayout()
    Sync-VisibleSwatches
    $request=$script:Actions[-1]
    if ($request.payload.kind -ne 'paper' -or $request.payload.photoId -ne '44' -or $request.payload.ids.Count -ne 1 -or
        $request.payload.ids[0] -ne 'paper') { throw 'Cannot switch to current-photo paper samples.' }
    $fixture.swatchErrors=@{paper=@{paper='test render error'}}
    Apply-WorkspaceState $fixture
    Sync-VisibleSwatches
    if ($script:SwatchGrid.Children[0].ToolTip -ne 'test render error') { throw 'A sample error was hidden.' }
    Click-Control $script:SwatchButtons.paper
    Sync-VisibleSwatches
    if ($script:Actions[-1].payload.ids.Count -ne 0) { throw 'Closing the browser left renders queued.' }
    $fixture.directScan=$true
    Apply-WorkspaceState $fixture
    if ($script:SwatchButtons.paper.IsEnabled) { throw 'Direct scan offered a paper sample.' }
    $fixture.export.format='di'
    Apply-WorkspaceState $fixture
    if ($script:SwatchButtons.film.IsEnabled -or $script:SwatchHint.Visibility -ne 'Collapsed') {
        throw 'Cineon offered a finished-colour sample.'
    }
    $fixture.filmPresets=@('胶片与相纸')
    $fixture.fileName='亮度'
    $fixture.photoId='43'
    $script:FilmPresetName.Text='未提交的名称'
    $range=$script:Fields | Where-Object key -eq 'film_ev'
    $control=$range.control
    $expanded=$range.parent.Parent.IsExpanded
    Select-Value $controls.WorkspaceLanguage en
    $action=$script:Actions[-1]
    if ($action.kind -ne 'language' -or $action.payload.value -ne 'en') { throw 'Language selector did not dispatch a global preference.' }
    $languageRequest=$script:Actions.Count
    Apply-WorkspaceState $fixture
    if ($controls.WorkspaceLanguage.SelectedItem.Tag -cne 'en') { throw 'An earlier snapshot overwrote the pending preference.' }
    $fixture.language='en'; $fixture.languagePreference='en'; $fixture.status='Ready.'
    Show-Notice '请选择胶片配方。'
    $count=$script:Actions.Count
    Apply-WorkspaceState $fixture
    On-WorkspaceReply @{id=$languageRequest;ok=$true}
    $root.UpdateLayout()
    if ($controls.Before.Content -cne 'Original' -or $controls.Close.ToolTip -cne 'Close workspace' -or
        $script:SwatchButtons.film.Content -cne 'Film samples' -or $range.parent.Parent.Header -cne 'Exposure and print' -or
        [Windows.Automation.AutomationProperties]::GetName($control) -cne 'Film exposure (EV)' -or
        $controls.WorkspaceLanguage.Items[0].Content -cne 'Match Lightroom Classic') {
        throw ("Unexpected live translations: {0} | {1} | {2} | {3} | {4} | {5}" -f $controls.Before.Content,
            $controls.Close.ToolTip,$script:SwatchButtons.film.Content,$range.parent.Parent.Header,
            [Windows.Automation.AutomationProperties]::GetName($control),$controls.WorkspaceLanguage.Items[0].Content)
    }
    if ($script:ResultsText.Text -cne 'No exports yet.' -or $script:RecipeUi.measure.Text -cne 'Waiting for preview measurements.' -or
        $controls.Status.Text -cne 'Ready.') {
        throw 'Dynamic workspace text stayed in Chinese.'
    }
    if ($controls.FileName.Text -cne '亮度' -or $script:FilmPresetBox.Items[0].Content -cne '胶片与相纸' -or
        $script:FilmPresetName.Text -cne '未提交的名称' -or $script:Actions.Count -ne $count -or
        $range.parent.Parent.IsExpanded -ne $expanded -or $range.control -ne $control) { throw 'Language switch changed user content, layout state or queued an edit.' }
    Select-Value $controls.WorkspaceLanguage zh
    $count=$script:Actions.Count
    On-WorkspaceReply @{id=$count;ok=$false;error='Unable to save the interface language.'}
    if ($controls.WorkspaceLanguage.SelectedItem.Tag -cne 'en' -or $controls.Status.Text -cne 'Unable to save the interface language.' -or
        $script:Actions.Count -ne $count -or $script:PendingLanguage) { throw 'Failed preference save did not correctly restore the confirmed choice.' }
    $fixture.language='zh';$fixture.languagePreference='auto'
    Apply-WorkspaceState $fixture
    if ($controls.Before.Content -cne '原图' -or $controls.WorkspaceLanguage.SelectedItem.Tag -cne 'auto' -or
        [Windows.Automation.AutomationProperties]::GetName($control) -cne '胶片曝光 EV') { throw 'Automatic language could not switch the live UI back to Chinese.' }
    function Send-WorkspaceAction($kind,$payload) { return }
    Click-Control $controls.Refresh
    if ($controls.Status.Text -cne '无法向 Lightroom Classic 发送操作。') { throw 'The disconnected action lacked a localized message.' }
    Select-Value $controls.WorkspaceLanguage en
    if ($controls.WorkspaceLanguage.SelectedItem.Tag -cne 'auto' -or $controls.Status.Text -cne '无法发送界面语言设置。') {
        throw 'Unavailable session did not restore the confirmed preference and explain the failure.'
    }
    $script:Window.FindName('RailWidth').Width=[Windows.GridLength]::new(265)
    $root.UpdateLayout();$root.UpdateLayout()
    $languageBox=$controls.WorkspaceLanguage
    if ([Windows.Controls.DockPanel]::GetDock($languageBox.Parent.Children[0]) -ne 'Top' -or $languageBox.ActualWidth -lt 180) {
        throw 'A narrow sidebar clipped the language control.'
    }
    Write-Output 'Passed sidebar edits, inspection, A/B comparison, visible stock samples and live bilingual controls.'
} finally {
    if ($testSource) { $testSource.Dispose() }
    foreach ($file in @($testStatePath,$testSnapshot)) { if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) } }
    [IO.Directory]::Delete($testFolder)
}
