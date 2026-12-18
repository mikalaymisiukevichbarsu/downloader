# =============================================================================
#  Downloader · скрипт, который приходит на ПК пользователя
# =============================================================================
#  Запуск одной командой в Windows PowerShell:
#
#      irm "https://<домен>/run" | iex
#
#  Файл лежит на сервере как шаблон. Роут app/api/run/route.ts подставляет в
#  него актуальный каталог из Supabase (base64, чтобы не ломалась кодировка и
#  кавычки) и отдаёт как text/plain; charset=utf-8.
#
#  Этап 4: тёмное окно WPF — блоки программ с чекбоксами, выбор диска,
#  прогресс, лог, асинхронное скачивание и тихая установка.
# =============================================================================

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Net.Http

# --- данные, встроенные сервером при отдаче --------------------------------

$script:AppsJsonB64 = '__APPS_JSON_B64__'
$script:LoadErrorB64 = '__ERROR_B64__'
$script:RunnerUrl = '__SERVER_URL__'
# Сервер подставляет 1 для /run?check=1: окно работает, но ничего не устанавливает.
$script:CheckMode = '__CHECK_MODE__' -eq '1'

# Иконка окна (64×64 PNG, синяя плитка со стрелкой) в base64 — без внешних файлов.
$script:IconPngB64 = 'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAABeElEQVR4nO2bPXLDIBCFH9+4ia+UXC0ukqvFV4rLZFyoUWzrxwsr8fIVKhDs8tgVzAAqWsDrx/ePdsD5dCxz65ZeRK8dDHoWP0dDWdOop2zARfw9bUxV6I2xRmQOTtG/pZVxgQuDZmTOIcvx1/vLn7K3z0vzfpSM9L8lPmsQ2JL4Oe+jQeYgc5A5yBxkDjIHmYPMQeYgc5A5yBxkDjIHmYPMQeYgc5A5h2iDEXt6UzYiN05RMLV3daPtI3OoYbRWFtSwiyoR3dlag4rMoabxqKjVnFhRZZ7tfO1VBZlDCydro9jipBg1YqmYVsfkyBxaOpsb1ZaXJFBjpsR1f0Nka5Dh9F6UMy5JoSTGYjPEX/n/BJTIEPWs6G8iAzLFh+4Jtr7fFzV4LPnBaEviI/yeT8fCXsVH+UfmcH088xlkT2Jr/Q+aGRe07ES2+NBVIDsTQuaAc8CKsHXGGpmq0BO3tJVHDXr5mepRUFnbcC9MaShLjO0lI5YE7hesXYortcytfAAAAABJRU5ErkJggg=='

function Show-FatalMessage {
    param([string]$Text)
    [void][Windows.MessageBox]::Show($Text, 'Downloader', 'OK', 'Error')
}

function Get-PluralWord {
    param(
        [int]$Count,
        [string]$One,
        [string]$Few,
        [string]$Many
    )

    $mod100 = $Count % 100
    $mod10 = $Count % 10

    if ($mod100 -ge 11 -and $mod100 -le 14) { return $Many }
    if ($mod10 -eq 1) { return $One }
    if ($mod10 -ge 2 -and $mod10 -le 4) { return $Few }
    return $Many
}

function Test-IsAdmin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

# WPF требует STA-поток: в Windows PowerShell 5.1 консоль уже такая,
# а в pwsh по умолчанию MTA — там окно не создать.
if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA) {
    Show-FatalMessage 'Окно не создать: PowerShell работает не в STA. Запустите команду в Windows PowerShell 5.1.'
    return
}

$loadError = ''
if ($script:LoadErrorB64) {
    $loadError = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($script:LoadErrorB64))
}

if ($loadError) {
    Show-FatalMessage $loadError
    return
}

$apps = @()
$appsJson = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($script:AppsJsonB64))
if ($appsJson.Trim()) {
    # ConvertFrom-Json в Windows PowerShell 5.1 не всегда разворачивает JSON-массив:
    # результат бывает вложенным в массив из одного элемента. Сначала сохраняем
    # результат в переменную (пайплайн склеил бы объекты), затем страхуемся.
    $parsedApps = ConvertFrom-Json -InputObject $appsJson
    $apps = @($parsedApps)
    if ($apps.Count -eq 1 -and $apps[0] -is [System.Array]) {
        $apps = @($apps[0])
    }
}

# =============================================================================
#  Разметка окна (тёмная тема; цвета совпадают с админкой)
# =============================================================================

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Установка программ"
        Height="820" Width="940"
        MinHeight="700" MinWidth="880"
        WindowStartupLocation="CenterScreen"
        Background="#0B0D12"
        Foreground="#E6EDF3"
        FontFamily="Segoe UI"
        UseLayoutRounding="True"
        SnapsToDevicePixels="True">
  <Window.Resources>

    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#12161D"/>
      <Setter Property="BorderBrush" Value="#232A34"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="12"/>
    </Style>

    <Style x:Key="CategoryHeader" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#8B949E"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Margin" Value="2,16,0,4"/>
    </Style>

    <!-- Чекбокс: свой шаблон, иначе в тёмной теме он белый. -->
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="#E6EDF3"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="2,5,0,5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="Box" Width="18" Height="18" CornerRadius="5"
                      BorderThickness="1.2" BorderBrush="#3D4653"
                      Background="#0D1117" VerticalAlignment="Center">
                <Path x:Name="Tick" Data="M 3.5,9 L 7.5,13 L 14.5,4.5"
                      Stroke="#FFFFFF" StrokeThickness="2"
                      StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                      StrokeLineJoin="Round" Visibility="Collapsed"
                      HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <ContentPresenter Margin="11,0,0,0" VerticalAlignment="Center"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Box" Property="Background" Value="#3B82F6"/>
                <Setter TargetName="Box" Property="BorderBrush" Value="#3B82F6"/>
                <Setter TargetName="Tick" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Box" Property="BorderBrush" Value="#5B9BFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="BaseButton" TargetType="Button">
      <Setter Property="Foreground" Value="#C9D1D9"/>
      <Setter Property="Background" Value="#171C24"/>
      <Setter Property="BorderBrush" Value="#2A323D"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Height" Value="38"/>
      <Setter Property="Padding" Value="18,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}"
                    CornerRadius="9" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.86"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.7"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="Bd" Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource BaseButton}">
      <Setter Property="Background" Value="#3B82F6"/>
      <Setter Property="BorderBrush" Value="#3B82F6"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>

    <Style x:Key="GhostButton" TargetType="Button" BasedOn="{StaticResource BaseButton}">
      <Setter Property="Background" Value="#171C24"/>
      <Setter Property="BorderBrush" Value="#2A323D"/>
    </Style>

    <Style x:Key="DarkProgress" TargetType="ProgressBar">
      <Setter Property="Height" Value="6"/>
      <Setter Property="Foreground" Value="#3B82F6"/>
      <Setter Property="Background" Value="#1A2029"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Border Background="{TemplateBinding Background}" CornerRadius="3">
              <Grid x:Name="PART_Track">
                <Border x:Name="PART_Indicator" HorizontalAlignment="Left"
                        Background="{TemplateBinding Foreground}" CornerRadius="3"/>
              </Grid>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="DarkCombo" TargetType="ComboBox">
      <Setter Property="Foreground" Value="#E6EDF3"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Height" Value="38"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton x:Name="Toggle" Focusable="False" ClickMode="Press"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Bd" Background="#0D1117" BorderBrush="#2A323D"
                            BorderThickness="1" CornerRadius="9">
                      <Path Data="M 0,0 L 5,5 L 10,0" Stroke="#8B949E" StrokeThickness="1.6"
                            HorizontalAlignment="Right" VerticalAlignment="Center"
                            Margin="0,0,13,0"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="Bd" Property="BorderBrush" Value="#3D4653"/>
                      </Trigger>
                      <Trigger Property="IsChecked" Value="True">
                        <Setter TargetName="Bd" Property="BorderBrush" Value="#3B82F6"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter x:Name="Selection"
                                Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                Margin="12,0,34,0" VerticalAlignment="Center"
                                IsHitTestVisible="False"/>
              <Popup x:Name="PART_Popup" Placement="Bottom"
                     IsOpen="{TemplateBinding IsDropDownOpen}"
                     AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border Background="#12161D" BorderBrush="#2A323D" BorderThickness="1"
                        CornerRadius="9" Padding="4" Margin="0,4,0,0"
                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}">
                  <ScrollViewer MaxHeight="220">
                    <ItemsPresenter/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="#E6EDF3"/>
      <Setter Property="Padding" Value="10,7"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Bd" Background="Transparent" CornerRadius="6"
                    Padding="{TemplateBinding Padding}">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1F2632"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#16233B"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="LogBox" TargetType="TextBox">
      <Setter Property="Background" Value="#0D1117"/>
      <Setter Property="Foreground" Value="#C9D1D9"/>
      <Setter Property="BorderBrush" Value="#232A34"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="10,8"/>
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="IsReadOnly" Value="True"/>
      <Setter Property="TextWrapping" Value="NoWrap"/>
      <Setter Property="VerticalScrollBarVisibility" Value="Auto"/>
      <Setter Property="HorizontalScrollBarVisibility" Value="Auto"/>
    </Style>

    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#8B949E"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>

  </Window.Resources>

  <Grid Margin="24,20,24,20">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <StackPanel Grid.Row="0" Margin="0,0,0,16">
      <TextBlock Text="Установка программ" FontSize="21" FontWeight="SemiBold"/>
      <TextBlock x:Name="Subtitle" Foreground="#8B949E" FontSize="12.5" Margin="0,5,0,0"/>
    </StackPanel>

    <Border Grid.Row="1" Style="{StaticResource Card}" Padding="14,6,14,10">
      <ScrollViewer VerticalScrollBarVisibility="Auto"
                    HorizontalScrollBarVisibility="Disabled"
                    Padding="4,0,6,0">
        <ScrollViewer.Resources>
          <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="10"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
              <Setter.Value>
                <ControlTemplate TargetType="ScrollBar">
                  <Grid Background="Transparent">
                    <Track x:Name="PART_Track" IsDirectionReversed="True">
                      <Track.DecreaseRepeatButton>
                        <RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False"/>
                      </Track.DecreaseRepeatButton>
                      <Track.Thumb>
                        <Thumb>
                          <Thumb.Template>
                            <ControlTemplate TargetType="Thumb">
                              <Border Background="#3A4250" CornerRadius="5" Margin="2,2"/>
                            </ControlTemplate>
                          </Thumb.Template>
                        </Thumb>
                      </Track.Thumb>
                      <Track.IncreaseRepeatButton>
                        <RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False"/>
                      </Track.IncreaseRepeatButton>
                    </Track>
                  </Grid>
                </ControlTemplate>
              </Setter.Value>
            </Setter>
          </Style>
        </ScrollViewer.Resources>
        <StackPanel x:Name="ProgramsPanel"/>
      </ScrollViewer>
    </Border>

    <StackPanel Grid.Row="2" Margin="0,14,0,0">
      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>

        <TextBlock Grid.Column="0" Text="Папка установки" Foreground="#8B949E"
                   FontSize="12.5" VerticalAlignment="Center" Margin="0,0,12,0"/>

        <ComboBox Grid.Column="1" x:Name="DriveCombo" Style="{StaticResource DarkCombo}"
                  Width="330" HorizontalAlignment="Left"/>

        <StackPanel Grid.Column="2" Orientation="Horizontal">
          <Button x:Name="SelectAllButton" Style="{StaticResource GhostButton}"
                  Content="Выбрать все" Margin="0,0,8,0"/>
          <Button x:Name="ClearAllButton" Style="{StaticResource GhostButton}"
                  Content="Снять все"/>
        </StackPanel>
      </Grid>

      <Grid Margin="0,10,0,0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>

        <TextBlock Grid.Column="0" Text="Свой путь" Foreground="#8B949E"
                   FontSize="12.5" VerticalAlignment="Center" Margin="0,0,12,0"/>

        <TextBox Grid.Column="1" x:Name="CustomPathBox" Height="32"
                 Background="#0E1116" Foreground="#E6E8EC" CaretBrush="#E6E8EC"
                 BorderBrush="#2A2F3A" BorderThickness="1" Padding="8,6"
                 FontSize="13" FontFamily="Segoe UI"
                 ToolTip="Необязательно. Абсолютный путь, например D:\Apps. Переопределяет диск."/>

        <TextBlock Grid.Column="2" Text="например, D:\Apps — переопределяет диск"
                   Foreground="#6E7681" FontSize="11.5" VerticalAlignment="Center"
                   Margin="12,0,0,0"/>
      </Grid>
    </StackPanel>

    <Grid Grid.Row="3" Margin="0,14,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <ProgressBar Grid.Column="0" x:Name="InstallProgress"
                   Style="{StaticResource DarkProgress}" VerticalAlignment="Center"/>
      <TextBlock Grid.Column="1" x:Name="StatusText" Style="{StaticResource Hint}"
                 MinWidth="260" TextAlignment="Right" Margin="14,0,0,0"/>
    </Grid>

    <TextBox Grid.Row="4" x:Name="LogBox" Style="{StaticResource LogBox}"
             Height="150" Margin="0,14,0,0"/>

    <Grid Grid.Row="5" Margin="0,14,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>

      <TextBlock Grid.Column="0" x:Name="HintText" Style="{StaticResource Hint}"
                 TextTrimming="CharacterEllipsis" Margin="0,0,14,0"/>

      <StackPanel Grid.Column="1" Orientation="Horizontal">
        <Button x:Name="ElevateButton" Style="{StaticResource GhostButton}"
                Content="Запустить от администратора" Visibility="Collapsed" Margin="0,0,8,0"/>
        <Button x:Name="InstallButton" Style="{StaticResource PrimaryButton}"
                Content="Установить выбранное" Padding="22,0" Margin="0,0,8,0"/>
        <Button x:Name="CloseButton" Style="{StaticResource GhostButton}" Content="Закрыть"/>
      </StackPanel>
    </Grid>
  </Grid>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Parse($xaml)

# Иконка окна и панели задач: PNG приходит строкой base64, декодируем в память.
try {
    $iconStream = New-Object System.IO.MemoryStream(,[Convert]::FromBase64String($script:IconPngB64))
    $iconDecoder = [Windows.Media.Imaging.PngBitmapDecoder]::new(
        $iconStream,
        [Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
        [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $window.Icon = $iconDecoder.Frames[0]
} catch {
    # иконка не критична — окно работает и без неё
}

$programsPanel = $window.FindName('ProgramsPanel')
$subtitle = $window.FindName('Subtitle')
$driveCombo = $window.FindName('DriveCombo')
$customPathBox = $window.FindName('CustomPathBox')
$installProgress = $window.FindName('InstallProgress')
$statusText = $window.FindName('StatusText')
$logBox = $window.FindName('LogBox')
$installButton = $window.FindName('InstallButton')
$closeButton = $window.FindName('CloseButton')
$selectAllButton = $window.FindName('SelectAllButton')
$clearAllButton = $window.FindName('ClearAllButton')
$hintText = $window.FindName('HintText')

if ($script:CheckMode) {
    $window.Title = 'Проверка установки программ'
    $installButton.Content = 'Проверить выбранное'
}

# =============================================================================
#  Состояние
# =============================================================================

$script:CheckedBoxes = New-Object System.Collections.ArrayList
$script:Installing = $false
$script:IsAdmin = Test-IsAdmin
$script:Worker = $null
$script:WorkerHandle = $null
$script:Queue = $null
$script:QueueTimer = $null

# =============================================================================
#  Данные на форме
# =============================================================================

function Update-SelectionInfo {
    $selected = 0
    foreach ($box in $script:CheckedBoxes) {
        if ($box.IsChecked) { $selected++ }
    }

    $total = $script:CheckedBoxes.Count
    $categoryCount = $script:CategoryCount

    $subtitle.Text = ('{0} {1} в {2} {3} · выбрано {4}' -f `
        $total,
        (Get-PluralWord $total 'программа' 'программы' 'программ'),
        $categoryCount,
        (Get-PluralWord $categoryCount 'разделе' 'разделах' 'разделах'),
        $selected)
    if ($script:CheckMode) {
        $subtitle.Text = 'РЕЖИМ ПРОВЕРКИ · ' + $subtitle.Text
    }

    if ($script:Installing) { return }

    if ($selected -eq 0) {
        $installButton.IsEnabled = $false
        $statusText.Text = 'Отметьте программы для установки'
    } else {
        $installButton.IsEnabled = $true
        $verb = if ($script:CheckMode) { 'проверке' } else { 'установке' }
        $statusText.Text = ('Готово к {0}: {1}' -f $verb, $selected)
    }
}

function Add-LogLine {
    param([string]$Text)

    if ($null -eq $Text) { $Text = '' }
    if ($logBox.Text.Length -gt 0) {
        $logBox.AppendText("`r`n")
    }
    $logBox.AppendText($Text)
    $logBox.ScrollToEnd()
}

# --- программы, сгруппированные по разделам --------------------------------

$groups = $apps | Group-Object -Property {
    $value = ''
    if ($_.PSObject.Properties['category']) { $value = "$($_.category)".Trim() }
    if ($value) { $value } else { 'Прочее' }
}

$script:CategoryCount = @($groups).Count

$mutedBrush = [Windows.Media.BrushConverter]::new().ConvertFromString('#8B949E')

foreach ($group in (@($groups) | Sort-Object Name)) {
    $header = New-Object Windows.Controls.TextBlock
    $header.Text = $group.Name.ToUpper()
    $header.Style = $window.FindResource('CategoryHeader')
    $header.VerticalAlignment = 'Center'

    $blockToggle = New-Object Windows.Controls.CheckBox
    $blockToggle.Content = 'весь блок'
    $blockToggle.FontSize = 11
    $blockToggle.Foreground = $mutedBrush
    $blockToggle.Margin = '14,0,0,0'
    $blockToggle.VerticalAlignment = 'Center'
    $blockToggle.ToolTip = 'Отметить или снять все программы раздела'

    $headerRow = New-Object Windows.Controls.StackPanel
    $headerRow.Orientation = 'Horizontal'
    [void]$headerRow.Children.Add($header)
    [void]$headerRow.Children.Add($blockToggle)
    [void]$programsPanel.Children.Add($headerRow)

    $groupBoxes = @()

    foreach ($app in $group.Group) {
        $checkbox = New-Object Windows.Controls.CheckBox
        $checkbox.Content = $app.name
        $checkbox.Tag = $app
        $checkbox.ToolTip = ('Тип: {0} · Аргументы: {1}' -f $app.installer_type, $app.silent_args)
        $checkbox.Add_Click({ Update-SelectionInfo })
        [void]$script:CheckedBoxes.Add($checkbox)
        [void]$programsPanel.Children.Add($checkbox)
        $groupBoxes += $checkbox
    }

    $blockToggle.Tag = $groupBoxes
    $blockToggle.Add_Click({
        $state = $this.IsChecked
        foreach ($box in @($this.Tag)) { $box.IsChecked = $state }
        Update-SelectionInfo
    })
}

if ($script:CheckedBoxes.Count -eq 0) {
    $empty = New-Object Windows.Controls.TextBlock
    $empty.Text = 'В каталоге пока нет программ. Добавьте их в админ-панели.'
    $empty.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString('#8B949E')
    $empty.Margin = '2,18,0,0'
    [void]$programsPanel.Children.Add($empty)
}

# --- доступные диски --------------------------------------------------------

$defaultDriveIndex = 0
$driveIndex = 0

foreach ($drive in [IO.DriveInfo]::GetDrives()) {
    if (-not $drive.IsReady) { continue }
    if ($drive.DriveType -ne [IO.DriveType]::Fixed -and $drive.DriveType -ne [IO.DriveType]::Removable) {
        continue
    }

    $root = $drive.RootDirectory.FullName.TrimEnd('\')
    $freeGb = [math]::Round($drive.AvailableFreeSpace / 1GB)

    $item = New-Object Windows.Controls.ComboBoxItem
    $item.Content = ('{0}\ · {1:N0} ГБ свободно' -f $root, $freeGb)
    $item.Tag = $root

    if ($root -ieq $env:SystemDrive) { $defaultDriveIndex = $driveIndex }

    [void]$driveCombo.Items.Add($item)
    $driveIndex++
}

if ($driveCombo.Items.Count -gt 0) {
    $driveCombo.SelectedIndex = $defaultDriveIndex
}

# --- подсказка в подвале ----------------------------------------------------

$elevateButton = $window.FindName('ElevateButton')

if ($script:CheckMode) {
    $hintText.Text = 'Режим проверки: ничего не устанавливается, права администратора не нужны'
} elseif ($script:IsAdmin) {
    $hintText.Text = 'Права администратора: есть'
} else {
    $hintText.Text = 'Нет прав администратора — UAC у каждого установщика'
    $hintText.ToolTip = 'Установщики запросят UAC по одному. Кнопка справа перезапускает окно сразу с правами администратора.'
    $elevateButton.Visibility = 'Visible'

    $elevateButton.Add_Click({
        if (-not $script:RunnerUrl -or $script:RunnerUrl -like '__*') {
            $hintText.Text = 'Адрес скрипта неизвестен — перезапустите команду вручную'
            return
        }

        try {
            $argumentList = @(
                '-NoProfile'
                '-ExecutionPolicy'
                'Bypass'
                '-Command'
                ('irm ''{0}'' | iex' -f $script:RunnerUrl)
            )
            Start-Process -FilePath 'powershell.exe' -ArgumentList $argumentList -Verb RunAs | Out-Null
            $window.Close()
        } catch {
            $hintText.Text = 'Запрос прав администратора отменён'
        }
    })
}

Update-SelectionInfo

# =============================================================================
#  Фоновая установка
# =============================================================================

$workerScript = @'
param($JobsJson, $Queue, $CheckOnly)

$ErrorActionPreference = 'Stop'
[void][System.Reflection.Assembly]::LoadWithPartialName('System.Net.Http')

function Post {
    param([hashtable]$Message)
    $Queue.Enqueue([pscustomobject]$Message)
}

function Save-AppFile {
    param(
        [string]$Url,
        [string]$Path,
        [string]$Label,
        [double]$Base,
        [double]$Span
    )

    # Редиректы разбираем руками: AllowAutoRedirect=false + цикл по Location.
    # Так работает и HTTPS -> HTTP, и обратно, и ссылки Telegram/Discord.
    $handler = New-Object System.Net.Http.HttpClientHandler
    $handler.AllowAutoRedirect = $false
    $client = New-Object System.Net.Http.HttpClient($handler)
    $client.Timeout = [TimeSpan]::FromMinutes(60)
    $client.DefaultRequestHeaders.UserAgent.ParseAdd('Mozilla/5.0 (Windows NT 10.0; Win64; x64)')

    $current = $Url
    $response = $null

    for ($attempt = 0; $attempt -lt 10; $attempt++) {
        $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, $current)
        $response = $client.SendAsync($request, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()

        $code = [int]$response.StatusCode
        $location = $response.Headers.Location

        if ($code -ge 300 -and $code -lt 400 -and $null -ne $location) {
            if (-not $location.IsAbsoluteUri) {
                $location = [Uri]::new([Uri]$current, $location)
            }
            Post @{ Kind = 'log'; Text = ('  редирект {0} -> {1}' -f $code, $location.AbsoluteUri) }
            $current = $location.AbsoluteUri
            $response.Dispose()
            $response = $null
            continue
        }

        break
    }

    if ($null -eq $response) {
        throw 'Слишком много редиректов'
    }

    if (-not $response.IsSuccessStatusCode) {
        throw ('HTTP {0} {1}' -f [int]$response.StatusCode, $response.ReasonPhrase)
    }

    $total = $response.Content.Headers.ContentLength
    $stream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
    $file = [IO.File]::Create($Path)

    try {
        $buffer = New-Object byte[] 81920
        $done = 0
        $lastReport = [DateTime]::MinValue

        while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $file.Write($buffer, 0, $read)
            $done += $read

            $now = [DateTime]::UtcNow
            if (($now - $lastReport).TotalMilliseconds -gt 120) {
                $lastReport = $now
                $fraction = 0
                if ($total -and $total -gt 0) {
                    $fraction = [math]::Min(1.0, $done / [double]$total)
                }

                $doneMb = [math]::Round($done / 1MB, 1)
                Post @{ Kind = 'progress'; Value = ($Base + $fraction * $Span) }

                if ($total -and $total -gt 0) {
                    $totalMb = [math]::Round($total / 1MB, 1)
                    Post @{ Kind = 'status'; Text = ('{0}: {1} из {2} МБ' -f $Label, $doneMb, $totalMb) }
                } else {
                    Post @{ Kind = 'status'; Text = ('{0}: {1} МБ' -f $Label, $doneMb) }
                }
            }
        }
    } finally {
        $file.Close()
        $stream.Dispose()
        $response.Dispose()
        $client.Dispose()
    }
}

function Get-ArgumentsLine {
    param([string]$Pattern, [string]$Type, [string]$Directory)

    if (-not $Pattern) { return '' }

    if ($Type -eq 'NSIS') {
        # NSIS требует /D= без кавычек и последним аргументом.
        # Кавычки вокруг плейсхолдера в шаблоне снимаем.
        return $Pattern.Replace('"{INSTALLDIR}"', '{INSTALLDIR}').Replace('{INSTALLDIR}', $Directory)
    }

    # Путь оборачиваем в кавычки ровно один раз: если они уже стоят в шаблоне
    # вокруг плейсхолдера, вторая пара ломает msiexec (код 1639).
    $quoted = '"' + $Directory + '"'
    return $Pattern.Replace('"{INSTALLDIR}"', $quoted).Replace('{INSTALLDIR}', $quoted)
}

function Test-ArgumentsLine {
    param([string]$Arguments, [string]$Type)

    $problems = @()
    if (-not $Arguments) { return $problems }

    if ($Arguments -match '""') { $problems += 'двойные кавычки в аргументах' }
    if (([regex]::Matches($Arguments, '"')).Count % 2 -ne 0) { $problems += 'непарные кавычки в аргументах' }

    if ($Type -eq 'NSIS' -and $Arguments -match '/D=') {
        $tail = $Arguments.Substring($Arguments.IndexOf('/D=') + 3)
        if ($tail -match ' /') { $problems += '/D= должен быть последним аргументом NSIS' }
        if ($tail.StartsWith('"')) { $problems += '/D= не должен быть в кавычках' }
    }

    return $problems
}

function Get-ErrorText {
    param($ErrorRecord)

    # GetAwaiter().GetResult() оборачивает реальную причину в несколько слоёв
    # («Исключение при вызове GetResult…») — показываем самую внутреннюю.
    $ex = $ErrorRecord.Exception
    while ($null -ne $ex.InnerException) { $ex = $ex.InnerException }
    return $ex.Message
}

function Test-AppUrl {
    param([string]$Url)

    # Только заголовки: тело не читаем, на диск ничего не пишем.
    # Таймаут короче установочного: проверка не должна висеть на мёртвой ссылке.
    $handler = New-Object System.Net.Http.HttpClientHandler
    $handler.AllowAutoRedirect = $false
    $client = New-Object System.Net.Http.HttpClient($handler)
    $client.Timeout = [TimeSpan]::FromSeconds(90)
    $client.DefaultRequestHeaders.UserAgent.ParseAdd('Mozilla/5.0 (Windows NT 10.0; Win64; x64)')

    try {
        $current = $Url
        $response = $null

        for ($attempt = 0; $attempt -lt 10; $attempt++) {
            $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, $current)
            $response = $client.SendAsync($request, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()

            $code = [int]$response.StatusCode
            $location = $response.Headers.Location

            if ($code -ge 300 -and $code -lt 400 -and $null -ne $location) {
                if (-not $location.IsAbsoluteUri) {
                    $location = [Uri]::new([Uri]$current, $location)
                }
                Post @{ Kind = 'log'; Text = ('  редирект {0} -> {1}' -f $code, $location.AbsoluteUri) }
                $current = $location.AbsoluteUri
                $response.Dispose()
                $response = $null
                continue
            }

            break
        }

        if ($null -eq $response) {
            return @{ Ok = $false; Message = 'слишком много редиректов'; Size = $null }
        }

        $size = $response.Content.Headers.ContentLength
        $message = ('HTTP {0} {1}' -f [int]$response.StatusCode, $response.ReasonPhrase)
        if ($response.IsSuccessStatusCode -and $size) {
            $message += (', {0:N1} МБ' -f ($size / 1MB))
        }
        $ok = $response.IsSuccessStatusCode
        $response.Dispose()

        return @{ Ok = $ok; Message = $message; Size = $size }
    } finally {
        $client.Dispose()
    }
}

$parsedJobs = ConvertFrom-Json -InputObject $JobsJson
$jobs = @($parsedJobs)
if ($jobs.Count -eq 1 -and $jobs[0] -is [System.Array]) {
    $jobs = @($jobs[0])
}
$total = $jobs.Count
$index = 0
$failed = New-Object System.Collections.ArrayList

if ($CheckOnly) {
    Post @{ Kind = 'log'; Text = 'РЕЖИМ ПРОВЕРКИ: файлы не скачиваются, установщики не запускаются.' }
}

foreach ($job in $jobs) {
    $index++
    $span = 100.0 / [double]$total
    $base = ($index - 1) * $span

    Post @{ Kind = 'log'; Text = '' }
    Post @{ Kind = 'log'; Text = ('=== {0} ({1} из {2}) ===' -f $job.name, $index, $total) }

    if ($CheckOnly) {
        try {
            $problems = New-Object System.Collections.ArrayList

            Post @{ Kind = 'log'; Text = ('Ссылка: ' + $job.url) }
            $probe = Test-AppUrl -Url $job.url
            Post @{ Kind = 'log'; Text = ('  ' + $probe.Message) }
            if (-not $probe.Ok) { [void]$problems.Add('ссылка недоступна') }

            $arguments = Get-ArgumentsLine -Pattern $job.silent_args -Type $job.installer_type -Directory $job.target
            Post @{ Kind = 'log'; Text = ('Каталог: ' + $job.target) }
            if ($arguments) { Post @{ Kind = 'log'; Text = ('Аргументы: ' + $arguments) } }

            foreach ($problem in (Test-ArgumentsLine -Arguments $arguments -Type $job.installer_type)) {
                [void]$problems.Add($problem)
            }

            try {
                $drive = New-Object System.IO.DriveInfo([IO.Path]::GetPathRoot($job.target))
                if ($drive.IsReady -and $probe.Size -and $drive.AvailableFreeSpace -lt [long]$probe.Size) {
                    [void]$problems.Add(('мало места на ' + $drive.Name))
                }
            } catch {
                [void]$problems.Add('диск каталога установки не найден')
            }

            if ($job.installer_type -eq 'MSI') {
                $commandLine = 'msiexec.exe /i "%TEMP%\downloader_….msi" ' + $arguments
            } else {
                $commandLine = '"%TEMP%\downloader_….exe" ' + $arguments
            }
            Post @{ Kind = 'log'; Text = ('Команда: ' + $commandLine) }

            if ($problems.Count -gt 0) {
                Post @{ Kind = 'log'; Text = ('ПРОВЕРКА: ' + ($problems -join '; ')) }
                [void]$failed.Add($job.name)
            } else {
                Post @{ Kind = 'log'; Text = 'ПРОВЕРКА OK: ссылка доступна, аргументы корректны.' }
            }
        } catch {
            Post @{ Kind = 'log'; Text = ('Ошибка: ' + (Get-ErrorText $_)) }
            [void]$failed.Add($job.name)
        }

        Post @{ Kind = 'progress'; Value = ($base + $span) }
        continue
    }

    $extension = '.exe'
    if ($job.installer_type -eq 'MSI') { $extension = '.msi' }

    $temp = Join-Path ([IO.Path]::GetTempPath()) ('downloader_' + [guid]::NewGuid().ToString('N') + $extension)

    try {
        Post @{ Kind = 'log'; Text = ('Ссылка: ' + $job.url) }
        Post @{ Kind = 'status'; Text = ('Скачивание: ' + $job.name) }

        Save-AppFile -Url $job.url -Path $temp -Label $job.name -Base $base -Span ($span * 0.6)

        $sizeMb = [math]::Round((Get-Item $temp).Length / 1MB, 2)
        Post @{ Kind = 'log'; Text = ('Скачано: {0} МБ' -f $sizeMb) }

        $arguments = Get-ArgumentsLine -Pattern $job.silent_args -Type $job.installer_type -Directory $job.target
        Post @{ Kind = 'status'; Text = ('Установка: ' + $job.name) }
        Post @{ Kind = 'log'; Text = ('Каталог: ' + $job.target) }
        if ($arguments) { Post @{ Kind = 'log'; Text = ('Аргументы: ' + $arguments) } }

        $process = $null
        if ($job.installer_type -eq 'MSI') {
            $process = Start-Process -FilePath 'msiexec.exe' `
                -ArgumentList ('/i "' + $temp + '" ' + $arguments) -Wait -PassThru
        } else {
            $process = Start-Process -FilePath $temp -ArgumentList $arguments -Wait -PassThru
        }

        $code = $process.ExitCode
        Post @{ Kind = 'progress'; Value = ($base + $span) }

        if ($code -eq 0 -or $code -eq 3010 -or $code -eq 1641) {
            if ($code -eq 0) {
                Post @{ Kind = 'log'; Text = 'Установлено (код 0).' }
            } else {
                Post @{ Kind = 'log'; Text = ('Установлено (код {0}, нужна перезагрузка).' -f $code) }
            }
        } else {
            Post @{ Kind = 'log'; Text = ('Ошибка установки, код {0}.' -f $code) }
            [void]$failed.Add($job.name)
        }
    } catch {
        Post @{ Kind = 'log'; Text = ('Ошибка: ' + (Get-ErrorText $_)) }
        [void]$failed.Add($job.name)
    } finally {
        if (Test-Path -LiteralPath $temp) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        }
    }
}

$summary = ''
if ($failed.Count -eq 0) {
    if ($CheckOnly) {
        $summary = ('Проверка завершена: {0} без замечаний' -f $total)
    } else {
        $summary = ('Готово: установлено {0}' -f $total)
    }
} else {
    if ($CheckOnly) {
        $summary = ('Проверка завершена: замечаний {0} из {1}' -f $failed.Count, $total)
        Post @{ Kind = 'log'; Text = ('С замечаниями: ' + ($failed -join ', ')) }
    } else {
        $summary = ('Завершено с ошибками: {0} из {1}' -f $failed.Count, $total)
        Post @{ Kind = 'log'; Text = ('Не удалось: ' + ($failed -join ', ')) }
    }
}

Post @{ Kind = 'done'; Text = $summary }
'@

function Complete-Installation {
    param([string]$Summary)

    if ($null -ne $script:QueueTimer) {
        $script:QueueTimer.Stop()
    }

    $script:Installing = $false
    $installButton.IsEnabled = $true
    $driveCombo.IsEnabled = $true
    $customPathBox.IsEnabled = $true
    $selectAllButton.IsEnabled = $true
    $clearAllButton.IsEnabled = $true
    $installProgress.Value = 100
    $statusText.Text = $Summary
    Add-LogLine ''
    Add-LogLine $Summary

    try {
        if ($null -ne $script:Worker) { $script:Worker.Dispose() }
    } catch {
        # воркер мог ещё не закончить — не мешаем закрытию окна
    }

    $script:Worker = $null
    $script:WorkerHandle = $null
}

function Read-Queue {
    $message = $null

    while ($null -ne $script:Queue -and $script:Queue.TryDequeue([ref]$message)) {
        switch ($message.Kind) {
            'log' { Add-LogLine $message.Text }
            'status' { $statusText.Text = $message.Text }
            'progress' { $installProgress.Value = [double]$message.Value }
            'done' { Complete-Installation $message.Text }
        }
        $message = $null
    }
}

function Resolve-InstallRoot {
    param(
        [string]$CustomPath,
        $DriveItem,
        [int]$SelectedCount
    )

    $custom = ([string]$CustomPath).Trim()

    if ($custom) {
        if ($custom -notmatch '^[A-Za-z]:') {
            return @{ Ok = $false; Message = 'Свой путь должен быть абсолютным, например D:\Apps' }
        }
        if ($custom.Substring(2) -match '[<>:*?"|]') {
            return @{ Ok = $false; Message = 'В пути есть недопустимые символы' }
        }

        $rootDrive = $custom.Substring(0, 2) + '\'
        if (-not (Test-Path -LiteralPath $rootDrive)) {
            return @{ Ok = $false; Message = ('Диск ' + $rootDrive + ' не найден') }
        }

        return @{
            Ok = $true
            Root = $custom.TrimEnd('\')
            # Для одной программы свой путь — точная папка установки,
            # для нескольких — базовая папка с подпапками программ.
            UseRootAsIs = ($SelectedCount -eq 1)
        }
    }

    if ($null -eq $DriveItem) {
        return @{ Ok = $false; Message = 'Выберите диск для установки' }
    }

    return @{ Ok = $true; Root = [string]$DriveItem.Tag; UseRootAsIs = $false }
}

function Start-Installation {
    if ($script:Installing) { return }

    $selected = @()
    foreach ($box in $script:CheckedBoxes) {
        if ($box.IsChecked) { $selected += $box.Tag }
    }

    if ($selected.Count -eq 0) {
        $statusText.Text = 'Отметьте хотя бы одну программу'
        return
    }

    $resolved = Resolve-InstallRoot -CustomPath ([string]$customPathBox.Text) `
                                   -DriveItem $driveCombo.SelectedItem `
                                   -SelectedCount $selected.Count

    if (-not $resolved.Ok) {
        $statusText.Text = $resolved.Message
        return
    }

    $root = $resolved.Root
    $useRootAsIs = [bool]$resolved.UseRootAsIs

    $jobs = @()
    foreach ($app in $selected) {
        $folder = ($app.name -replace '[\\/:*?"<>|]', '').Trim()
        if (-not $folder) { $folder = 'Program' }

        $target = if ($useRootAsIs) { $root } else { Join-Path $root $folder }

        $jobs += [pscustomobject]@{
            name           = $app.name
            url            = $app.url
            installer_type = $app.installer_type
            silent_args    = $app.silent_args
            target         = $target
        }
    }

    $jobsJson = ConvertTo-Json -InputObject @($jobs) -Depth 4 -Compress

    $logBox.Text = ''
    $installProgress.Value = 0
    Add-LogLine ('Папка установки: ' + $root)
    Add-LogLine ('Выбрано программ: {0}' -f $jobs.Count)
    if ($script:CheckMode) {
        Add-LogLine 'РЕЖИМ ПРОВЕРКИ: ничего не скачивается и не устанавливается'
    }

    $script:Installing = $true
    $installButton.IsEnabled = $false
    $driveCombo.IsEnabled = $false
    $customPathBox.IsEnabled = $false
    $selectAllButton.IsEnabled = $false
    $clearAllButton.IsEnabled = $false
    $statusText.Text = 'Подготовка…'

    $script:Queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    $script:Worker = [powershell]::Create()
    [void]$script:Worker.AddScript($workerScript)
    [void]$script:Worker.AddArgument($jobsJson)
    [void]$script:Worker.AddArgument($script:Queue)
    [void]$script:Worker.AddArgument($script:CheckMode)
    $script:WorkerHandle = $script:Worker.BeginInvoke()

    $script:QueueTimer = New-Object Windows.Threading.DispatcherTimer
    $script:QueueTimer.Interval = [TimeSpan]::FromMilliseconds(150)
    $script:QueueTimer.Add_Tick({ Read-Queue })
    $script:QueueTimer.Start()
}

# --- обработчики ------------------------------------------------------------

$installButton.Add_Click({ Start-Installation })
$closeButton.Add_Click({ $window.Close() })

$selectAllButton.Add_Click({
    foreach ($box in $script:CheckedBoxes) { $box.IsChecked = $true }
    Update-SelectionInfo
})

$clearAllButton.Add_Click({
    foreach ($box in $script:CheckedBoxes) { $box.IsChecked = $false }
    Update-SelectionInfo
})

$window.Add_Closing({
    if ($script:Installing) {
        $answer = [Windows.MessageBox]::Show(
            'Установка ещё идёт. Закрыть окно?',
            'Downloader',
            'YesNo',
            'Warning')

        if ($answer -ne 'Yes') {
            $_.Cancel = $true
            return
        }

        try { if ($null -ne $script:Worker) { $script:Worker.Stop() } } catch { }
    }
})

# =============================================================================
#  Запуск
# =============================================================================

try {
    [void]$window.ShowDialog()
} catch {
    Show-FatalMessage ('Не удалось открыть окно: ' + $_.Exception.Message)
} finally {
    try {
        if ($null -ne $script:Worker) { $script:Worker.Dispose() }
    } catch { }
}
