function Add-SwatchControls($Panel) {
    $row=New-Object Windows.Controls.WrapPanel
    [void]$Panel.Children.Add($row)
    $script:SwatchButtons=@{}
    foreach ($item in @(,@('film','胶片试样'); ,@('paper','相纸试样'))) {
        $button=Add-PanelButton $row $item[1] {param($source,$eventArgs)
            if ($script:SwatchKind -eq $source.Tag) { $script:SwatchKind='' }
            else { $script:SwatchKind=$source.Tag }
            Update-SwatchCards $script:State
        }
        $button.Tag=$item[0]
        $button.IsEnabled=$false
        $script:SwatchButtons[$item[0]]=$button
    }
    $script:SwatchHint=Add-PanelText $Panel '当前照片的快速色彩试样。颗粒和纸边请在左侧成片中查看。'
    $script:SwatchHint.Visibility='Collapsed'
    $script:SwatchGrid=New-Object Windows.Controls.Primitives.UniformGrid
    $script:SwatchGrid.Columns=2
    $script:SwatchGrid.Visibility='Collapsed'
    [void]$Panel.Children.Add($script:SwatchGrid)
    $script:SwatchKind=''
    $script:SwatchCatalog=''
    $script:LastSwatchRequest=$null
    $script:LastSwatchKind=''
    $script:SwatchTimer=New-UiTimer 90 {
        $script:SwatchTimer.Stop()
        Sync-VisibleSwatches
    }
    $script:Controls.RailScroll.Add_ScrollChanged({ Request-SwatchUpdate })
    $script:SwatchGrid.Add_IsVisibleChanged({ Request-SwatchUpdate })
}

function Request-SwatchUpdate {
    if (($script:SwatchKind -or $script:LastSwatchKind) -and !$script:QaMode -and !$script:SwatchTimer.IsEnabled) {
        $script:SwatchTimer.Start()
    }
}

function New-SwatchCard($Option,[string]$Kind) {
    $button=New-Object Windows.Controls.Button
    $button.Margin='2'
    $button.Padding='3'
    $button.HorizontalContentAlignment='Stretch'
    $title=[string]$Option.Content
    $stack=New-Object Windows.Controls.StackPanel
    $stage=New-Object Windows.Controls.Grid
    $stage.Height=64
    $stage.Background='#212326'
    $image=New-Object Windows.Controls.Image
    $image.Stretch='Uniform'
    $status=New-Object Windows.Controls.TextBlock
    $status.Text=Get-UiText '等待试样'
    $status.HorizontalAlignment='Center'
    $status.VerticalAlignment='Center'
    $status.Foreground=$script:Window.FindResource('Muted')
    [void]$stage.Children.Add($image)
    [void]$stage.Children.Add($status)
    [void]$stack.Children.Add($stage)
    $caption=New-Object Windows.Controls.TextBlock
    $caption.Text=$title
    $caption.TextWrapping='Wrap'
    $caption.TextTrimming='CharacterEllipsis'
    $caption.TextAlignment='Center'
    $caption.FontSize=11
    $caption.Height=30
    [void]$stack.Children.Add($caption)
    $button.Content=$stack
    $button.ToolTip=$title
    [Windows.Automation.AutomationProperties]::SetName($button,$title)
    $button.Tag=@{id=[string]$Option.Tag;kind=$Kind;image=$image;status=$status;path=''}
    $button.Add_Click({param($source,$eventArgs)
        $card=$source.Tag
        if (!$source.IsEnabled -or $card.kind -ne $script:SwatchKind -or $card.photoId -cne $script:State.photoId -or
            $card.revision -ne $script:State.swatchRevision -or $source.Parent -ne $script:SwatchGrid) { return }
        Flush-Ranges
        Send-Edit recipe $card.kind $card.id $card.revision
    })
    return $button
}

function Update-SwatchCards($State) {
    $revision=Read-Member $State 'swatchRevision'
    $available=$State.photoId -and $null -ne $revision -and (Read-Member $State canEdit $true) -and
        (Get-FieldValue $State export format 'jpg') -ne 'di'
    $script:SwatchButtons.film.IsEnabled=[bool]$available
    $script:SwatchButtons.paper.IsEnabled=$available -and !$State.directScan -and (Read-Member $State canPaper $true)
    $kind=$script:SwatchKind
    if ($kind -and !$script:SwatchButtons[$kind].IsEnabled) { $kind=''; $script:SwatchKind='' }
    foreach ($key in $script:SwatchButtons.Keys) {
        $script:SwatchButtons[$key].BorderBrush=$(if ($key -eq $kind) {'#9DC0F3'} else {'#52555B'})
    }
    if ($kind) {
        $box=if ($kind -eq 'film') {$script:FilmBox} else {$script:PaperBox}
        $catalog=$kind + '/' + (($box.Items | ForEach-Object { "$($_.Tag):$($_.Content)" }) -join '|')
        if ($catalog -cne $script:SwatchCatalog) {
            $script:SwatchGrid.Children.Clear()
            foreach ($option in $box.Items) { [void]$script:SwatchGrid.Children.Add((New-SwatchCard $option $kind)) }
            $script:SwatchCatalog=$catalog
        }
        $selected=[string](Get-FieldValue $State recipe $kind '')
        foreach ($button in $script:SwatchGrid.Children) {
            $card=$button.Tag
            if ($card.photoId -cne $State.photoId -or $card.revision -ne $revision) {
                $card.photoId=[string]$State.photoId; $card.revision=$revision
                $card.image.Source=$null; $card.path=''
                $card.status.Text=Get-UiText '等待试样'; $card.status.Visibility='Visible'
                $button.ToolTip=$button.Content.Children[1].Text
            }
            $button.BorderBrush=$(if ($card.id -ceq $selected) {'#9DC0F3'} else {'#41454B'})
        }
    }
    $visibility=if ($kind) { 'Visible' } else { 'Collapsed' }
    $script:SwatchGrid.Visibility=$visibility
    $script:SwatchHint.Visibility=$visibility
    Request-SwatchUpdate
}

function Sync-VisibleSwatches {
    $kind=$script:SwatchKind
    if (!$kind) { $kind=$script:LastSwatchKind }
    $state=$script:State
    if (!$kind -or !$state.photoId -or $null -eq $state.swatchRevision) { return }
    $scroll=$script:Controls.RailScroll
    $images=Read-Member (Read-Member $state swatches) $kind
    $errors=Read-Member (Read-Member $state swatchErrors) $kind
    $ids=@(if ($script:SwatchGrid.IsVisible -and $script:SwatchKind) {
        foreach ($button in $script:SwatchGrid.Children) {
            $top=$button.TranslatePoint([Windows.Point]::new(0,0),$scroll).Y
            if ($button.ActualHeight -le 0 -or $top -ge $scroll.ViewportHeight -or $top+$button.ActualHeight -le 0) { continue }
            $card=$button.Tag
            $card.id
            $path=[string](Read-Member $images $card.id '')
            if ($card.path -cne $path) {
                $card.path=$path
                $card.image.Source=Read-PreviewImage $path
            }
            $reason=[string](Read-Member $errors $card.id '')
            $card.status.Visibility=$(if ($card.image.Source) {'Collapsed'} else {'Visible'})
            $card.status.Text=$(if ($reason -or ($path -and !$card.image.Source)) {Get-UiText '试样不可用'} else {Get-UiText '等待试样'})
            $button.ToolTip=$(if ($reason) { $reason } else { $button.Content.Children[1].Text })
        }
    })
    $signature="$($state.photoId)/$($state.swatchRevision)/$kind/" + ($ids -join '|')
    if ($signature -cne $script:LastSwatchRequest) {
        [void](Send-UiAction swatches @{kind=$kind;revision=$state.swatchRevision;ids=$ids})
        $script:LastSwatchRequest=$signature
    }
    $script:LastSwatchKind=if ($ids.Count) { $kind } else { '' }
}
