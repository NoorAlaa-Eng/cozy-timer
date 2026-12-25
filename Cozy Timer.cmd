<# :
@echo off
set "COZYTIMER=%~f0"
powershell -NoProfile -WindowStyle Hidden -Command "Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile -STA -Command . ([scriptblock]::Create([IO.File]::ReadAllText($env:COZYTIMER)))'"
exit
#>
# Cozy Timer: a focus timer with rain, a sleepy cat and your Spotify playlist. Nothing is installed.
# Version 1.0.0
# Settings and focus time are saved in %APPDATA%\CozyTimer. Delete that folder and this file to remove everything.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$isNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'CozyTimer_SingleInstance', [ref]$isNew)
if (-not $isNew) { exit }

try {
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
namespace Cozy {
    public static class Native {
        [DllImport("user32.dll")] public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("kernel32.dll")] public static extern bool FreeConsole();
        public static void Press(byte key) { keybd_event(key, 0, 1, UIntPtr.Zero); keybd_event(key, 0, 3, UIntPtr.Zero); }
    }
    // The sounds are made here, so there are no sound files to download
    public static class Sound {
        const int Rate = 22050;
        static MemoryStream Wav(double[] v, double gain) {
            MemoryStream s = new MemoryStream();
            BinaryWriter w = new BinaryWriter(s);
            w.Write(0x46464952); w.Write(36 + v.Length * 2); w.Write(0x45564157); w.Write(0x20746D66);
            w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(Rate); w.Write(Rate * 2); w.Write((short)2); w.Write((short)16);
            w.Write(0x61746164); w.Write(v.Length * 2);
            for (int i = 0; i < v.Length; i++) w.Write((short)(Math.Max(-1, Math.Min(1, v[i] * gain)) * 32000));
            w.Flush(); s.Position = 0;
            return s;
        }
        public static MemoryStream Rain(double volume) {
            Random r = new Random(7);
            int n = Rate * 12, fade = Rate;
            double[] a = new double[n + fade];
            double low = 0, mid = 0, slow = 0;
            for (int i = 0; i < a.Length; i++) {
                double x = r.NextDouble() * 2 - 1;
                low += 0.05 * (x - low); mid += 0.35 * (x - mid); slow += 0.0002 * (x - slow);
                a[i] = (low * 0.9 + (mid - low) * 0.22) * (1 + slow * 18);
            }
            // Single drops tapping on the window
            for (int d = 0; d < 260; d++) {
                int at = r.Next(a.Length - 1500);
                double f = 900 + r.NextDouble() * 2200, g = 0.02 + r.NextDouble() * 0.07;
                for (int i = 0; i < 1400; i++) a[at + i] += Math.Sin(i * f * 6.2832 / Rate) * Math.Exp(-i / 170.0) * g;
            }
            // Blend the end into the start so the loop has no gap
            double[] v = new double[n];
            for (int i = 0; i < n; i++) v[i] = a[i];
            for (int i = 0; i < fade; i++) {
                double k = (double)i / fade;
                v[i] = a[i] * Math.Sqrt(k) + a[n + i] * Math.Sqrt(1 - k);
            }
            return Wav(v, volume * 2.2);
        }
        public static MemoryStream Chime() {
            double[] v = new double[Rate * 3];
            double[] notes = { 523.25, 659.25, 783.99 };
            for (int k = 0; k < 3; k++)
                for (int i = k * Rate / 4; i < v.Length; i++) {
                    double t = (double)(i - k * Rate / 4) / Rate;
                    v[i] += (Math.Sin(6.2832 * notes[k] * t) + 0.25 * Math.Sin(6.2832 * notes[k] * 2 * t)) * Math.Exp(-t * 2.2) * Math.Min(1, t * 200) * 0.2;
                }
            return Wav(v, 1);
        }
    }
}
'@

# The hidden console is not needed any more
[void][Cozy.Native]::FreeConsole()

$dir = Join-Path $env:APPDATA 'CozyTimer'
[void][IO.Directory]::CreateDirectory($dir)
$dataFile = Join-Path $dir 'data.json'
$defaultLink = 'https://open.spotify.com/playlist/37i9dQZF1DWWQRwui0ExPn'

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Cozy Timer" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        FontFamily="Segoe UI" FontSize="13" Foreground="#FFFFF3E2" ResizeMode="NoResize" Topmost="True" ShowInTaskbar="False"
        SizeToContent="WidthAndHeight" WindowStartupLocation="Manual">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#FFFFF3E2"/>
      <Setter Property="Background" Value="#00FFFFFF"/>
      <Setter Property="Padding" Value="7"/>
      <Setter Property="Margin" Value="3"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Border Background="{TemplateBinding Background}" CornerRadius="13"/>
              <Border x:Name="Glow" Background="White" CornerRadius="13" Opacity="0"/>
              <ContentPresenter Margin="{TemplateBinding Padding}" VerticalAlignment="Center" HorizontalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Glow" Property="Opacity" Value="0.13"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Glow" Property="Opacity" Value="0.26"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="Slider">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Slider">
            <Grid Background="Transparent">
              <Border Height="4" CornerRadius="2" Background="#38FFFFFF" VerticalAlignment="Center"/>
              <Track x:Name="PART_Track">
                <Track.Thumb>
                  <Thumb Cursor="Hand">
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb"><Ellipse Width="16" Height="16" Fill="#FFE9A15F"/></ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="Box" Width="17" Height="17" CornerRadius="5" Background="#2EFFFFFF" Margin="0,0,8,0">
                <Path x:Name="Tick" Data="M 4,8.5 L 7.3,12 L 13,5.5" Stroke="#FF38231A" StrokeThickness="2.2" Visibility="Collapsed"
                      StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
              </Border>
              <ContentPresenter VerticalAlignment="Center"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Box" Property="Background" Value="#FFE9A15F"/>
                <Setter TargetName="Tick" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Small" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="#2EFFFFFF"/>
      <Setter Property="Padding" Value="10,4"/>
      <Setter Property="Margin" Value="0"/>
    </Style>
    <Style x:Key="Warm" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="#FFE9A15F"/>
      <Setter Property="Foreground" Value="#FF38231A"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="14,8"/>
    </Style>
  </Window.Resources>
  <Grid Margin="14">
    <Grid x:Name="Card" Width="320" Height="430">
      <Border Background="#FF33231F" CornerRadius="24" CacheMode="BitmapCache">
        <Border.Effect><DropShadowEffect BlurRadius="14" ShadowDepth="2" Direction="270" Opacity="0.5"/></Border.Effect>
      </Border>
      <Grid>
        <Grid.Clip><RectangleGeometry Rect="0,0,320,430" RadiusX="24" RadiusY="24"/></Grid.Clip>
        <Canvas x:Name="Outside" CacheMode="BitmapCache">
          <Rectangle Canvas.Left="5" Canvas.Top="5" Width="310" Height="300">
            <Rectangle.Fill>
              <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                <GradientStop x:Name="SkyTop" Color="#FF141B3A" Offset="0"/>
                <GradientStop x:Name="SkyLow" Color="#FF4A4C7E" Offset="1"/>
              </LinearGradientBrush>
            </Rectangle.Fill>
          </Rectangle>
          <Ellipse Canvas.Left="226" Canvas.Top="26" Width="74" Height="74" Fill="#18FFF3D0"/>
          <Ellipse Canvas.Left="240" Canvas.Top="40" Width="46" Height="46" Fill="#FFFBEBC8"/>
          <Ellipse Canvas.Left="252" Canvas.Top="52" Width="9" Height="9" Fill="#FFEBD8AE"/>
          <Ellipse Canvas.Left="267" Canvas.Top="65" Width="6" Height="6" Fill="#FFEBD8AE"/>
          <Canvas x:Name="City"/>
          <Rectangle Canvas.Left="5" Width="310" Height="140" Canvas.Top="166">
            <Rectangle.Fill>
              <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                <GradientStop Color="#00FFB46B" Offset="0"/><GradientStop Color="#46FFB46B" Offset="1"/>
              </LinearGradientBrush>
            </Rectangle.Fill>
          </Rectangle>
        </Canvas>
        <Canvas x:Name="Weather"/>

        <Border BorderBrush="#FF6B4635" BorderThickness="9,9,9,0" CornerRadius="24,24,0,0" Height="300" VerticalAlignment="Top"/>
        <Border Background="#FF33231F" Height="128" VerticalAlignment="Bottom"/>
        <Border Height="13" VerticalAlignment="Top" Margin="0,293,0,0" Background="#FF8A5C43" BorderBrush="#FFA9765A" BorderThickness="0,2,0,0"/>

        <Canvas>
          <Canvas Canvas.Left="24" Canvas.Top="249">
            <Path Data="M 74,38 C 98,42 104,30 94,24" Stroke="#FFD98B4B" StrokeThickness="8" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
            <Path Data="M 10,45 C 8,22 26,8 48,8 C 72,8 86,24 84,45 Z" Fill="#FFE9A15F">
              <Path.RenderTransform><ScaleTransform x:Name="Breath" ScaleX="1" ScaleY="1" CenterX="46" CenterY="45"/></Path.RenderTransform>
            </Path>
            <Path Data="M 46,9 L 48,20 M 58,10 L 59,20 M 69,15 L 68,24" Stroke="#FFC9793B" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
            <Path Data="M 2,22 L 4,8 L 13,15 Z M 21,15 L 30,8 L 32,22 Z" Fill="#FFE9A15F" Stroke="#FFE9A15F" StrokeThickness="2" StrokeLineJoin="Round"/>
            <Ellipse Canvas.Left="0" Canvas.Top="13" Width="34" Height="30" Fill="#FFF0AE70"/>
            <Path Data="M 7,28 Q 10,31 13,28 M 21,28 Q 24,31 27,28" Stroke="#FF5A3423" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
            <Path Data="M 15.4,32 L 18.6,32 L 17,34 Z" Fill="#FFD9776A"/>
          </Canvas>
          <TextBlock x:Name="Zzz" Canvas.Left="62" Canvas.Top="232" Text="z z" FontSize="13" FontStyle="Italic" Opacity="0.7">
            <TextBlock.RenderTransform><TranslateTransform x:Name="ZzzMove"/></TextBlock.RenderTransform>
          </TextBlock>
          <Canvas Canvas.Left="246" Canvas.Top="258">
            <Path x:Name="Steam1" Data="M 12,-3 C 8,-9 16,-13 12,-20" Stroke="#90FFFFFF" StrokeThickness="2.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round">
              <Path.RenderTransform><TranslateTransform/></Path.RenderTransform></Path>
            <Path x:Name="Steam2" Data="M 22,-3 C 18,-9 26,-13 22,-20" Stroke="#90FFFFFF" StrokeThickness="2.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round">
              <Path.RenderTransform><TranslateTransform/></Path.RenderTransform></Path>
            <Path Data="M 32,9 C 45,7 45,25 30,24" Stroke="#FFD96C5F" StrokeThickness="4.5"/>
            <Path Data="M 1,2 L 34,2 L 34,22 C 34,31 29,36 23,36 L 12,36 C 6,36 1,31 1,22 Z" Fill="#FFE57F70"/>
            <Ellipse Canvas.Left="1" Canvas.Top="-1" Width="33" Height="7" Fill="#FF6B3E2C"/>
            <Path Data="M 17.5,24 C 10,18 12,12 17.5,16 C 23,12 25,18 17.5,24 Z" Fill="#FFFFF3E2"/>
          </Canvas>
        </Canvas>

        <StackPanel VerticalAlignment="Top" HorizontalAlignment="Center" Margin="0,92,0,0" IsHitTestVisible="False">
          <TextBlock x:Name="Phase" Text="Focus" FontSize="16" HorizontalAlignment="Center" Opacity="0.9"/>
          <TextBlock x:Name="Clock" Text="25:00" FontSize="68" FontWeight="Light" HorizontalAlignment="Center" Margin="0,-6,0,0"/>
          <StackPanel x:Name="Dots" Orientation="Horizontal" HorizontalAlignment="Center"/>
        </StackPanel>

        <StackPanel VerticalAlignment="Bottom" Margin="0,0,0,8">
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
            <Button x:Name="BReset" ToolTip="Start this timer again"><Viewbox Width="20" Height="20"><Canvas Width="24" Height="24"><Path Data="M 19,12 A 7,7 0 1 1 16.95,7.05" Stroke="#FFFFF3E2" StrokeThickness="2" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 17.8,2.8 L 17.8,7.8 L 12.8,7.8" Stroke="#FFFFF3E2" StrokeThickness="2" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

            <Button x:Name="BStart" Style="{StaticResource Warm}" Content="Start" FontSize="16" Width="130"/>
            <Button x:Name="BSkip" ToolTip="Skip to the next part"><Viewbox Width="20" Height="20"><Canvas Width="24" Height="24"><Path Data="M 6,6 L 14.5,12 L 6,18 Z" Fill="#FFFFF3E2" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 18,6 L 18,18" Stroke="#FFFFF3E2" StrokeThickness="2.4" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
            <Button x:Name="BRain" ToolTip="Rain sound on or off"><Viewbox Width="21" Height="21"><Canvas Width="24" Height="24"><Path Data="M 7,14 A 4,4 0 0 1 7.4,6.1 A 5.2,5.2 0 0 1 17,7.4 A 3.4,3.4 0 0 1 17,14 Z" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 8.5,17 L 7.5,20 M 12.5,17 L 11.5,20 M 16.5,17 L 15.5,20" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

            <Button x:Name="BScene" ToolTip="Change the view: rain, snow or clear night"><Viewbox Width="21" Height="21"><Canvas Width="24" Height="24"><Path Data="M 14,4.2 A 8,8 0 1 0 19.8,14.6 A 6.6,6.6 0 0 1 14,4.2 Z" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

            <Button x:Name="BMusic" ToolTip="Music"><Viewbox Width="21" Height="21"><Canvas Width="24" Height="24"><Path Data="M 9,17.5 L 9,6.2 L 18,4.2 L 18,15.5" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 9,17.5 A 2.4,2 0 1 1 8.99,17.4 Z M 18,15.5 A 2.4,2 0 1 1 17.99,15.4 Z" Fill="#FFFFF3E2" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

            <Button x:Name="BSet" ToolTip="Settings"><Viewbox Width="21" Height="21"><Canvas Width="24" Height="24"><Path Data="M 4,7 L 20,7 M 4,12 L 20,12 M 4,17 L 20,17" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 9,5 L 9,9 M 15,10 L 15,14 M 7,15 L 7,19" Stroke="#FFFFF3E2" StrokeThickness="3" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

          </StackPanel>
          <TextBlock x:Name="Today" FontSize="12" Opacity="0.75" HorizontalAlignment="Center"/>
        </StackPanel>

        <Border x:Name="PMusic" Visibility="Collapsed" Background="#FF2A1D1F" CornerRadius="16" Margin="18,52,18,0" Padding="16,12" VerticalAlignment="Top" Height="236">
          <StackPanel>
            <TextBlock Text="Music" FontSize="16" FontWeight="SemiBold"/>
            <Button x:Name="BOpen" Style="{StaticResource Warm}" Content="Open my Spotify playlist" Margin="0,8,0,4"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
              <Button x:Name="BPlay" ToolTip="Play or pause"><Viewbox Width="20" Height="20"><Canvas Width="24" Height="24"><Path Data="M 5,6 L 12,12 L 5,18 Z" Fill="#FFFFF3E2" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 15.5,6 L 15.5,18 M 19.5,6 L 19.5,18" Stroke="#FFFFF3E2" StrokeThickness="2.2" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

              <Button x:Name="BNext" ToolTip="Next song"><Viewbox Width="20" Height="20"><Canvas Width="24" Height="24"><Path Data="M 6,6 L 14.5,12 L 6,18 Z" Fill="#FFFFF3E2" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 18,6 L 18,18" Stroke="#FFFFF3E2" StrokeThickness="2.4" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

            </StackPanel>
            <TextBlock Text="Paste a Spotify link to use your own:" Opacity="0.8" FontSize="12"/>
            <TextBox x:Name="Link" Margin="0,4,0,4" Padding="6,4" Background="#22FFFFFF" Foreground="#FFFFF3E2" CaretBrush="#FFFFF3E2" BorderBrush="#40FFFFFF" MaxLines="1"/>
            <TextBlock x:Name="LinkNote" FontSize="11.5" Opacity="0.8" TextWrapping="Wrap" Height="16"/>
            <CheckBox x:Name="AutoOpen" Foreground="#FFFFF3E2" Content="Open it when I press Start" Focusable="False" Margin="0,3,0,0"/>
          </StackPanel>
        </Border>

        <Border x:Name="PSet" Visibility="Collapsed" Background="#FF2A1D1F" CornerRadius="16" Margin="18,52,18,0" Padding="16,12" VerticalAlignment="Top" Height="236">
          <StackPanel>
            <TextBlock Text="Settings" FontSize="16" FontWeight="SemiBold" Margin="0,0,0,4"/>
            <DockPanel Margin="0,5" LastChildFill="False">
              <TextBlock Text="Focus" VerticalAlignment="Center"/>
              <Button x:Name="FocusUp" DockPanel.Dock="Right" Style="{StaticResource Small}" Content="+"/>
              <TextBlock x:Name="FocusVal" DockPanel.Dock="Right" Width="52" TextAlignment="Center" VerticalAlignment="Center"/>
              <Button x:Name="FocusDown" DockPanel.Dock="Right" Style="{StaticResource Small}" Content="-"/>
            </DockPanel>
            <DockPanel Margin="0,5" LastChildFill="False">
              <TextBlock Text="Break" VerticalAlignment="Center"/>
              <Button x:Name="ShortUp" DockPanel.Dock="Right" Style="{StaticResource Small}" Content="+"/>
              <TextBlock x:Name="ShortVal" DockPanel.Dock="Right" Width="52" TextAlignment="Center" VerticalAlignment="Center"/>
              <Button x:Name="ShortDown" DockPanel.Dock="Right" Style="{StaticResource Small}" Content="-"/>
            </DockPanel>
            <DockPanel Margin="0,5" LastChildFill="False">
              <TextBlock Text="Long break" VerticalAlignment="Center"/>
              <Button x:Name="LongUp" DockPanel.Dock="Right" Style="{StaticResource Small}" Content="+"/>
              <TextBlock x:Name="LongVal" DockPanel.Dock="Right" Width="52" TextAlignment="Center" VerticalAlignment="Center"/>
              <Button x:Name="LongDown" DockPanel.Dock="Right" Style="{StaticResource Small}" Content="-"/>
            </DockPanel>
            <DockPanel Margin="0,8,0,0">
              <TextBlock Text="Rain volume" VerticalAlignment="Center" Margin="0,0,12,0"/>
              <Slider x:Name="Volume" Minimum="5" Maximum="100" IsMoveToPointEnabled="True" Focusable="False" VerticalAlignment="Center"/>
            </DockPanel>
          </StackPanel>
        </Border>

        <StackPanel Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="12,12,0,0">
          <Button x:Name="BClose" ToolTip="Close"><Viewbox Width="16" Height="16"><Canvas Width="24" Height="24"><Path Data="M 7.5,7.5 L 16.5,16.5 M 16.5,7.5 L 7.5,16.5" Stroke="#FFFFF3E2" StrokeThickness="2" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

          <Button x:Name="BMini" ToolTip="Make it small"><Viewbox Width="16" Height="16"><Canvas Width="24" Height="24"><Path Data="M 7,12 L 17,12" Stroke="#FFFFF3E2" StrokeThickness="2" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

        </StackPanel>
      </Grid>
    </Grid>

    <Border x:Name="Pill" Visibility="Collapsed" CornerRadius="22" Background="#FF33231F" BorderBrush="#FF8A5C43" BorderThickness="1.5" Padding="12,3,6,3">
      <StackPanel Orientation="Horizontal">
        <TextBlock x:Name="PillPhase" VerticalAlignment="Center" Opacity="0.8" Margin="2,0,8,0"/>
        <TextBlock x:Name="PillClock" FontSize="22" VerticalAlignment="Center" Margin="0,-2,4,0"/>
        <Button x:Name="PillStart" ToolTip="Start or pause"><Viewbox Width="15" Height="15"><Canvas Width="24" Height="24"><Path Data="M 5,6 L 12,12 L 5,18 Z" Fill="#FFFFF3E2" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/><Path Data="M 15.5,6 L 15.5,18 M 19.5,6 L 19.5,18" Stroke="#FFFFF3E2" StrokeThickness="2.2" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

        <Button x:Name="PillBig" ToolTip="Make it big again"><Viewbox Width="15" Height="15"><Canvas Width="24" Height="24"><Path Data="M 13.5,5 L 19,5 L 19,10.5 M 19,5 L 13,11 M 10.5,19 L 5,19 L 5,13.5 M 5,19 L 11,13" Stroke="#FFFFF3E2" StrokeThickness="1.8" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/></Canvas></Viewbox></Button>

      </StackPanel>
    </Border>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
function Find($name) { $win.FindName($name) }

$st = @{
    Phase = 'Focus'; Running = $false; Remain = 0.0; Last = [DateTime]::UtcNow; Rounds = 0
    Focus = 25; Short = 5; Long = 15; Scene = 'Rain'; Sound = $true; Volume = 35
    Link = $defaultLink; AutoOpen = $true; Opened = $false; Mini = $false
    X = $null; Y = $null; Days = @{}; Loading = $true
}
$random = New-Object Random

function Read-Number($value, $low, $high, $fallback) {
    $n = 0.0
    if ($null -ne $value -and [double]::TryParse("$value", [ref]$n)) { [int][Math]::Max($low, [Math]::Min($high, $n)) } else { $fallback }
}
if (Test-Path -LiteralPath $dataFile) {
    try {
        $d = ConvertFrom-Json ([IO.File]::ReadAllText($dataFile))
        $st.Focus = Read-Number $d.focus 1 180 25
        $st.Short = Read-Number $d.short 1 60 5
        $st.Long = Read-Number $d.long 1 90 15
        $st.Volume = Read-Number $d.volume 5 100 35
        if ($d.scene -in 'Rain', 'Snow', 'Clear') { $st.Scene = $d.scene }
        $st.Sound = [bool]$d.sound; $st.AutoOpen = [bool]$d.autoOpen; $st.Mini = [bool]$d.mini
        if ($d.link) { $st.Link = [string]$d.link }
        $st.X = $d.x; $st.Y = $d.y
        if ($d.days) { foreach ($p in $d.days.PSObject.Properties) { $st.Days[$p.Name] = [double]$p.Value } }
    } catch { Copy-Item -LiteralPath $dataFile "$dataFile.bad" -Force }
}

function Save-Data {
    try {
        # Keep about two months of daily totals
        $days = @{}
        foreach ($k in ($st.Days.Keys | Sort-Object -Descending | Select-Object -First 60)) { $days[$k] = [Math]::Round($st.Days[$k]) }
        $o = @{ focus = $st.Focus; short = $st.Short; long = $st.Long; volume = $st.Volume; scene = $st.Scene; sound = $st.Sound
                autoOpen = $st.AutoOpen; mini = $st.Mini; link = $st.Link; x = $st.X; y = $st.Y; days = $days }
        [IO.File]::WriteAllText($dataFile, (ConvertTo-Json $o))
    } catch { }
}

function New-Brush($hex) { New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($hex)) }

# ---------- moving things ----------
function Start-Move($target, $property, $from, $to, $seconds, $delay, $back) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation ([double]$from), ([double]$to), (New-Object Windows.Duration ([TimeSpan]::FromSeconds($seconds)))
    $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    $a.BeginTime = [TimeSpan]::FromSeconds(-$delay)
    if ($back) { $a.AutoReverse = $true; $a.EasingFunction = New-Object Windows.Media.Animation.SineEase -Property @{ EasingMode = 'EaseInOut' } }
    [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($a, 24)
    $target.BeginAnimation($property, $a)
}
$moveX = [Windows.Media.TranslateTransform]::XProperty
$moveY = [Windows.Media.TranslateTransform]::YProperty
$fade  = [Windows.UIElement]::OpacityProperty

function Add-Shape($canvas, $shape, $x, $y) {
    [Windows.Controls.Canvas]::SetLeft($shape, $x); [Windows.Controls.Canvas]::SetTop($shape, $y)
    [void]$canvas.Children.Add($shape)
}
function New-Dot($w, $h, $hex) {
    $s = New-Object Windows.Shapes.Ellipse
    $s.Width = $w; $s.Height = $h; $s.Fill = New-Brush $hex
    $s
}

function Show-Weather {
    $c = Find 'Weather'
    $c.Children.Clear()
    if ($st.Mini) { return }
    if ($st.Scene -eq 'Rain') {
        for ($i = 0; $i -lt 60; $i++) {
            $near = $random.NextDouble()
            $l = New-Object Windows.Shapes.Line
            $l.X1 = 2; $l.Y1 = 0; $l.X2 = 0; $l.Y2 = 9 + 11 * $near
            $l.Stroke = New-Brush '#FFC4DCFF'; $l.StrokeThickness = 0.9 + 0.8 * $near; $l.Opacity = 0.25 + 0.4 * $near
            $t = New-Object Windows.Media.TranslateTransform
            $l.RenderTransform = $t
            Add-Shape $c $l ($random.NextDouble() * 320) -22
            Start-Move $t $moveY 0 330 (1.15 - 0.5 * $near) ($random.NextDouble() * 2) $false
        }
        # Slow drops running down the glass
        for ($i = 0; $i -lt 7; $i++) {
            $s = New-Dot 4 6 '#90E4F0FF'
            $t = New-Object Windows.Media.TranslateTransform
            $s.RenderTransform = $t
            Add-Shape $c $s (16 + $random.NextDouble() * 284) -8
            Start-Move $t $moveY 0 310 (9 + $random.NextDouble() * 12) ($random.NextDouble() * 20) $false
        }
    }
    elseif ($st.Scene -eq 'Snow') {
        for ($i = 0; $i -lt 46; $i++) {
            $w = 2 + $random.NextDouble() * 3.5
            $s = New-Dot $w $w '#FFFFFFFF'
            $s.Opacity = 0.45 + 0.5 * $random.NextDouble()
            $t = New-Object Windows.Media.TranslateTransform
            $s.RenderTransform = $t
            Add-Shape $c $s ($random.NextDouble() * 320) -8
            Start-Move $t $moveY 0 315 (7 + $random.NextDouble() * 7) ($random.NextDouble() * 14) $false
            Start-Move $t $moveX -9 9 (2 + $random.NextDouble() * 2) ($random.NextDouble() * 4) $true
        }
    }
    else {
        for ($i = 0; $i -lt 42; $i++) {
            $w = 1.2 + $random.NextDouble() * 1.8
            $s = New-Dot $w $w '#FFFFFBEA'
            Add-Shape $c $s (12 + $random.NextDouble() * 296) (12 + $random.NextDouble() * 170)
            Start-Move $s $fade 0.2 1 (1.2 + $random.NextDouble() * 2.5) ($random.NextDouble() * 5) $true
        }
        # Fireflies
        for ($i = 0; $i -lt 9; $i++) {
            $s = New-Dot 5 5 '#FFFFE27A'
            $t = New-Object Windows.Media.TranslateTransform
            $s.RenderTransform = $t
            Add-Shape $c $s (20 + $random.NextDouble() * 270) (195 + $random.NextDouble() * 80)
            Start-Move $s $fade 0 0.95 (1 + $random.NextDouble() * 1.6) ($random.NextDouble() * 4) $true
            Start-Move $t $moveX -16 16 (3 + $random.NextDouble() * 3) ($random.NextDouble() * 6) $true
            Start-Move $t $moveY -10 10 (2 + $random.NextDouble() * 3) ($random.NextDouble() * 6) $true
        }
    }
}

# Houses outside the window, a few with the lights on
$houses = New-Object Random 11
foreach ($row in @{ Color = '#FF3A3D69'; Low = 60; High = 105; Lit = 0.18 }, @{ Color = '#FF262A4D'; Low = 34; High = 74; Lit = 0.32 }) {
    $x = -6
    while ($x -lt 320) {
        $w = 26 + $houses.Next(26); $h = $row.Low + $houses.Next($row.High - $row.Low)
        $b = New-Object Windows.Shapes.Rectangle
        $b.Width = $w; $b.Height = $h; $b.RadiusX = 2; $b.RadiusY = 2; $b.Fill = New-Brush $row.Color
        Add-Shape (Find 'City') $b $x (300 - $h)
        for ($wy = 300 - $h + 8; $wy -lt 285; $wy += 12) {
            for ($wx = $x + 6; $wx -lt $x + $w - 7; $wx += 9) {
                if ($houses.NextDouble() -lt $row.Lit) {
                    $p = New-Object Windows.Shapes.Rectangle
                    $p.Width = 4; $p.Height = 6; $p.Fill = New-Brush '#FFFFD27F'; $p.Opacity = 0.55 + 0.4 * $houses.NextDouble()
                    Add-Shape (Find 'City') $p $wx $wy
                }
            }
        }
        $x += $w + $houses.Next(5)
    }
}

Start-Move (Find 'Breath') ([Windows.Media.ScaleTransform]::ScaleYProperty) 1 1.045 2.1 0 $true
Start-Move (Find 'ZzzMove') $moveY 3 -7 2.4 0 $true
Start-Move (Find 'Zzz') $fade 0.15 0.8 2.4 0 $true
Start-Move (Find 'Steam1').RenderTransform $moveY 3 -7 2.8 0 $false
Start-Move (Find 'Steam1') $fade 0.8 0 2.8 0 $false
Start-Move (Find 'Steam2').RenderTransform $moveY 3 -7 2.8 1.4 $false
Start-Move (Find 'Steam2') $fade 0.8 0 2.8 1.4 $false

# ---------- sound ----------
$player = New-Object System.Media.SoundPlayer
$bell = New-Object System.Media.SoundPlayer
function Update-Rain {
    try {
        $player.Stop()
        if ($st.Sound) {
            $player.Stream = [Cozy.Sound]::Rain([Math]::Pow($st.Volume / 100, 1.6))
            $player.PlayLooping()
        }
    } catch { }
    (Find 'BRain').Opacity = if ($st.Sound) { 1 } else { 0.4 }
}
# Windows plays one of these at a time, so the rain comes back after the bell
$afterBell = New-Object Windows.Threading.DispatcherTimer
$afterBell.Interval = [TimeSpan]::FromSeconds(3)
$afterBell.Add_Tick({ $afterBell.Stop(); Update-Rain })
function Invoke-Bell {
    try { $bell.Stream = [Cozy.Sound]::Chime(); $bell.Play() } catch { }
    $afterBell.Stop(); $afterBell.Start()
}

# ---------- music ----------
# Turns a shared Spotify link into the short form the Spotify app opens; anything else gives nothing
function Get-SpotifyId($text) {
    if ("$text".Trim() -match '^(?:https://open\.spotify\.com/(?:intl-[a-z-]+/)?|spotify:)(playlist|album|track|artist|show|episode)[/:]([A-Za-z0-9]{10,40})(?:\?\S*)?$') {
        @{ Kind = $Matches[1]; Id = $Matches[2] }
    }
}
function Open-Music {
    $s = Get-SpotifyId $st.Link
    if (-not $s) { $s = Get-SpotifyId $defaultLink }
    $st.Opened = $true
    try {
        if (Test-Path -LiteralPath 'Registry::HKEY_CLASSES_ROOT\spotify') { Start-Process "spotify:$($s.Kind):$($s.Id)" }
        else { Start-Process "https://open.spotify.com/$($s.Kind)/$($s.Id)" }
        (Find 'LinkNote').Text = 'Opened. Press play in Spotify the first time.'
    } catch { (Find 'LinkNote').Text = 'Spotify could not be opened.' }
}

# ---------- timer ----------
$names = @{ Focus = 'Focus'; Short = 'Break'; Long = 'Long break' }
function Get-Today { [DateTime]::Now.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }

function Update-View {
    $left = [int][Math]::Ceiling([Math]::Max(0.0, $st.Remain))
    $text = '{0:00}:{1:00}' -f [Math]::Floor($left / 60), ($left % 60)
    if ((Find 'Clock').Text -ne $text) { (Find 'Clock').Text = $text; (Find 'PillClock').Text = $text }
    $min = [Math]::Floor([double]$st.Days[(Get-Today)] / 60)
    (Find 'Today').Text = if ($min -ge 60) { "Focused today: $([Math]::Floor($min / 60)) h $($min % 60) min" } else { "Focused today: $min min" }
}

function Set-Phase($phase) {
    $st.Phase = $phase
    $st.Remain = [double]$st[$phase] * 60
    (Find 'Phase').Text = $names[$phase]; (Find 'PillPhase').Text = $names[$phase]
    # Night for focus, a warm sunset for breaks
    $sky = if ($phase -eq 'Focus') { '#FF141B3A', '#FF4A4C7E' } else { '#FF4B2C5E', '#FFD9806B' }
    $i = 0
    foreach ($stop in 'SkyTop', 'SkyLow') {
        $a = New-Object Windows.Media.Animation.ColorAnimation ([Windows.Media.ColorConverter]::ConvertFromString($sky[$i])), (New-Object Windows.Duration ([TimeSpan]::FromSeconds(2.5)))
        (Find $stop).BeginAnimation([Windows.Media.GradientStop]::ColorProperty, $a)
        $i++
    }
    # Four dots: one fills after each focus round, then comes the long break
    $dots = Find 'Dots'
    $dots.Children.Clear()
    $done = if ($phase -eq 'Long') { 4 } else { $st.Rounds % 4 }
    for ($k = 0; $k -lt 4; $k++) {
        $o = New-Dot 8 8 $(if ($k -lt $done) { '#FFE9A15F' } else { '#45FFFFFF' })
        $o.Margin = New-Object Windows.Thickness 4, 2, 4, 0
        [void]$dots.Children.Add($o)
    }
    Update-View
}

function Set-Running($on) {
    $st.Running = $on
    $st.Last = [DateTime]::UtcNow
    (Find 'BStart').Content = if ($on) { 'Pause' } else { 'Start' }
    if ($on -and $st.AutoOpen -and -not $st.Opened) { Open-Music }
    if (-not $on) { Save-Data }
}

function Complete-Phase {
    if ($st.Phase -eq 'Focus') {
        $st.Rounds++
        Set-Phase $(if ($st.Rounds % 4 -eq 0) { 'Long' } else { 'Short' })
    } else {
        # Wait for the person to come back before the next focus round
        Set-Phase 'Focus'
        Set-Running $false
    }
    Invoke-Bell
    Save-Data
}

$sinceSave = @{ Seconds = 0.0 }
$tick = New-Object Windows.Threading.DispatcherTimer
$tick.Interval = [TimeSpan]::FromMilliseconds(250)
$tick.Add_Tick({
    if (-not $st.Running) { return }
    $now = [DateTime]::UtcNow
    # Whole numbers must be written 0.0 and 5.0 here, or PowerShell rounds the result
    # If the PC slept, that time does not count
    $gone = [Math]::Max(0.0, [Math]::Min(5.0, ($now - $st.Last).TotalSeconds))
    $st.Last = $now
    $gone = [Math]::Min($gone, $st.Remain)
    $st.Remain -= $gone
    if ($st.Phase -eq 'Focus') { $day = Get-Today; $st.Days[$day] = [double]$st.Days[$day] + $gone }
    $sinceSave.Seconds += $gone
    if ($sinceSave.Seconds -ge 60) { $sinceSave.Seconds = 0.0; Save-Data }
    if ($st.Remain -le 0.001) { Complete-Phase } else { Update-View }
})

# ---------- buttons ----------
function Show-Panel($name) {
    foreach ($p in 'PMusic', 'PSet') {
        $open = $p -eq $name -and (Find $p).Visibility -ne 'Visible'
        (Find $p).Visibility = if ($open) { 'Visible' } else { 'Collapsed' }
    }
}
function Set-Mini($on) {
    $st.Mini = [bool]$on
    Show-Panel ''
    (Find 'Card').Visibility = if ($on) { 'Collapsed' } else { 'Visible' }
    (Find 'Pill').Visibility = if ($on) { 'Visible' } else { 'Collapsed' }
    Show-Weather
    Save-Data
}
function Update-Place {
    if ($null -eq $st.X) { return }
    $sp = [Windows.SystemParameters]
    $win.Left = [Math]::Max($sp::VirtualScreenLeft - 14, [Math]::Min($st.X, $sp::VirtualScreenLeft + $sp::VirtualScreenWidth - $win.ActualWidth + 14))
    $win.Top = [Math]::Max($sp::VirtualScreenTop - 14, [Math]::Min($st.Y, $sp::VirtualScreenTop + $sp::VirtualScreenHeight - $win.ActualHeight + 14))
}

(Find 'BStart').Add_Click({ Set-Running (-not $st.Running) })
(Find 'PillStart').Add_Click({ Set-Running (-not $st.Running) })
(Find 'BReset').Add_Click({ Set-Running $false; Set-Phase $st.Phase })
(Find 'BSkip').Add_Click({
    if ($st.Phase -eq 'Focus') { Set-Phase 'Short' } else { Set-Phase 'Focus' }
})
(Find 'BRain').Add_Click({ $st.Sound = -not $st.Sound; $afterBell.Stop(); Update-Rain; Save-Data })
(Find 'BScene').Add_Click({
    $st.Scene = @{ Rain = 'Snow'; Snow = 'Clear'; Clear = 'Rain' }[$st.Scene]
    Show-Weather; Save-Data
})
(Find 'BMusic').Add_Click({ Show-Panel 'PMusic' })
(Find 'BSet').Add_Click({ Show-Panel 'PSet' })
(Find 'BMini').Add_Click({ Set-Mini $true })
(Find 'PillBig').Add_Click({ Set-Mini $false })
(Find 'BClose').Add_Click({ $win.Close() })
(Find 'BOpen').Add_Click({ Open-Music })
(Find 'BPlay').Add_Click({ [Cozy.Native]::Press(0xB3) })
(Find 'BNext').Add_Click({ [Cozy.Native]::Press(0xB0) })

(Find 'Link').Text = $st.Link
(Find 'Link').Add_GotKeyboardFocus({ (Find 'Link').SelectAll() })
(Find 'Link').Add_TextChanged({
    $text = (Find 'Link').Text.Trim()
    if (Get-SpotifyId $text) { $st.Link = $text; $st.Opened = $false; (Find 'LinkNote').Text = 'Saved.'; Save-Data }
    else { (Find 'LinkNote').Text = 'That is not a Spotify link yet.' }
})
(Find 'AutoOpen').IsChecked = $st.AutoOpen
(Find 'AutoOpen').Add_Click({ $st.AutoOpen = [bool](Find 'AutoOpen').IsChecked; Save-Data })

function Update-Lengths { foreach ($k in 'Focus', 'Short', 'Long') { (Find "${k}Val").Text = "$($st[$k]) min" } }
function Step-Length($key, $way) {
    $step = if ($key -eq 'Focus') { 5 } else { 1 }
    $most = @{ Focus = 180; Short = 60; Long = 90 }[$key]
    $old = $st[$key]
    $st[$key] = [Math]::Max($step, [Math]::Min($most, $old + $way * $step))
    # Change the running timer by the same amount, never below one second
    if ($st.Phase -eq $key) { $st.Remain = [Math]::Max(1.0, $st.Remain + ($st[$key] - $old) * 60); Update-View }
    Update-Lengths; Save-Data
}
foreach ($k in 'Focus', 'Short', 'Long') {
    (Find "${k}Up").Tag = $k; (Find "${k}Down").Tag = $k
    (Find "${k}Up").Add_Click({ param($o, $e) Step-Length $o.Tag 1 })
    (Find "${k}Down").Add_Click({ param($o, $e) Step-Length $o.Tag -1 })
}
Update-Lengths

# Change the rain volume shortly after the slider stops
$volumeWait = New-Object Windows.Threading.DispatcherTimer
$volumeWait.Interval = [TimeSpan]::FromMilliseconds(350)
$volumeWait.Add_Tick({ $volumeWait.Stop(); Update-Rain; Save-Data })
(Find 'Volume').Value = $st.Volume
(Find 'Volume').Add_ValueChanged({ $st.Volume = [int](Find 'Volume').Value; $volumeWait.Stop(); $volumeWait.Start() })

$win.Add_MouseLeftButtonDown({ param($o, $e)
    if ($e.ButtonState -eq 'Pressed') { $win.DragMove(); $st.X = $win.Left; $st.Y = $win.Top; Save-Data }
})
$win.Add_SizeChanged({ Update-Place })
$win.Add_Closed({
    $tick.Stop(); $player.Stop(); Save-Data
    [Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown()
})
$win.Add_ContentRendered({
    if ($null -eq $st.X) {
        $area = [Windows.SystemParameters]::WorkArea
        $st.X = $area.Right - 360; $st.Y = $area.Bottom - 470
    }
    Update-Place
})

Set-Phase 'Focus'
Set-Mini $st.Mini
$win.Show()
# Started hidden, so make sure Windows does not hide this window too
[void][Cozy.Native]::ShowWindow((New-Object Windows.Interop.WindowInteropHelper $win).Handle, 5)
Update-Rain
$tick.Start()
[Windows.Threading.Dispatcher]::Run()
}
catch {
    [void][Windows.MessageBox]::Show("Cozy Timer could not start:`n`n$($_.Exception.Message)", 'Cozy Timer')
}
finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
[Environment]::Exit(0)
