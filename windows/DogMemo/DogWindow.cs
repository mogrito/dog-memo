using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using WF = System.Windows.Forms;

namespace DogMemo
{
    /// <summary>화면을 돌아다니는 강아지 창</summary>
    public sealed class DogWindow : Window
    {
        [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr window, int index);
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr window);
        [DllImport("user32.dll")] private static extern int SetWindowLong(IntPtr window, int index, int value);

        private readonly MemoStore store;
        private readonly DogBrain brain = new DogBrain();
        private readonly MemoWindow memo;
        private BitmapSource[] frames;
        /// <summary>준비 중이거나 준비한 그림의 표정과 크기</summary>
        private string wanted;
        private readonly Image image = new Image { Stretch = Stretch.Fill };
        private readonly ScaleTransform mirror = new ScaleTransform(1, 1);
        /// <summary>그리는 창 안에서 강아지의 위치</summary>
        private readonly TranslateTransform shift = new TranslateTransform();
        /// <summary>강아지를 그리는 화면 폭의 투명 창. 걷는 동안 움직이지 않고 클릭은 통과</summary>
        private Window stage;
        private readonly Canvas floor = new Canvas();
        /// <summary>그리는 창을 열 때 요청한 폭. 창에서 다시 읽은 값은 배율에 따라 끝자리가 달라 비교에 쓰지 않음</summary>
        private double stageWidth;
        private bool reopening;
        private TimeSpan last;
        private double pending;
        private readonly WF.NotifyIcon tray = new WF.NotifyIcon();
        private System.Drawing.Point startMouse;
        private Point startOrigin;
        private bool pressed, dragging;
        private int shown = -1;
        private static readonly string[][] Faces = { new[] { "웃음", "smile" }, new[] { "슬픔", "sad" }, new[] { "째림", "glare" } };
        /// <summary>고른 표정의 Faces 순서</summary>
        private int face = Math.Max(0, Math.Min(Faces.Length - 1, (int)Settings.Get("Face", 0)));

        public DogWindow(MemoStore store)
        {
            this.store = store;
            memo = new MemoWindow(store) { SettingsRequested = ShowMenu };
            Title = "메모";
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            // 클릭과 끌기만 받는 창. 완전히 투명하면 클릭이 통과하므로 보이지 않을 만큼만 채움
            Background = new SolidColorBrush(Color.FromArgb(1, 0, 0, 0));
            ResizeMode = ResizeMode.NoResize;
            Topmost = true;
            ShowInTaskbar = false;
            ShowActivated = false;
            WindowStartupLocation = WindowStartupLocation.Manual;
            image.RenderTransformOrigin = new Point(0.5, 0.5);
            image.RenderTransform = new TransformGroup { Children = { mirror, shift } };
            RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
            Resize(Settings.Get("Width", 80));

            Rect area = SystemParameters.WorkArea;
            brain.StayStill = Settings.Get("StayStill", 0) == 1;
            brain.X = brain.StayStill ? Settings.Get("X", area.Left + area.Width / 2) : area.Left + area.Width / 2;
            brain.Y = brain.StayStill ? Settings.Get("Y", area.Bottom - Height) : area.Bottom - Height;
            Left = brain.X;
            Top = brain.Y;

            AddTrayIcon();
        }

        /// <summary>작업표시줄 시계 옆 아이콘. 왼쪽 클릭은 메모 열고 닫기, 오른쪽 클릭은 설정</summary>
        private void AddTrayIcon()
        {
            using (Stream stream = typeof(DogWindow).Assembly.GetManifestResourceStream("dog.ico"))
                tray.Icon = new System.Drawing.Icon(stream, WF.SystemInformation.SmallIconSize);
            tray.Text = "메모";
            tray.MouseClick += (s, e) =>
            {
                if (e.Button == WF.MouseButtons.Left) Toggle();
                else if (e.Button == WF.MouseButtons.Right) ShowMenu(this);
            };
            tray.Visible = true;
            Application.Current.Exit += (s, e) => tray.Dispose();
        }

        /// <summary>그림을 뒤에서 준비하고 끝나면 교체. 준비하는 동안은 이전 그림으로 계속 동작</summary>
        private void LoadFrames()
        {
            double scale = DpiScale;
            int w = (int)Math.Round(Width * scale), h = (int)Math.Round(Height * scale);
            string name = "dog-" + Faces[face][1] + ".png", key = name + " " + w;
            if (key == wanted) return;
            wanted = key;
            Task.Run(() =>
            {
                BitmapSource[] made = MakeFrames(name, w, h);
                Dispatcher.BeginInvoke(new Action(() =>
                {
                    if (wanted != key) return;
                    frames = made;
                    shown = -1;
                }));
            });
        }

        /// <summary>화면에 나올 크기로 시트를 한 번에 줄인 뒤 한 장씩 분리. 원본은 해제</summary>
        private static BitmapSource[] MakeFrames(string name, int w, int h)
        {
            using (Stream stream = typeof(DogWindow).Assembly.GetManifestResourceStream(name))
            {
                BitmapSource sheet = BitmapFrame.Create(stream, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
                int rows = sheet.PixelHeight / 189, stride = w * 4;
                // 투명한 가장자리에 검은 테가 생기지 않도록 투명도를 곱한 형식으로 바꾼 뒤 축소
                var ready = new FormatConvertedBitmap(sheet, PixelFormats.Pbgra32, null, 0);
                var small = new CachedBitmap(new TransformedBitmap(ready, new ScaleTransform(w * 8.0 / sheet.PixelWidth, (double)h * rows / sheet.PixelHeight)),
                    BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
                var made = new BitmapSource[DogBrain.FrameCount];
                var pixels = new byte[stride * h];
                for (int i = 0; i < made.Length; i++)
                {
                    small.CopyPixels(new Int32Rect(i % 8 * w, i / 8 * h, w, h), pixels, stride, 0);
                    made[i] = BitmapSource.Create(w, h, 96, 96, PixelFormats.Pbgra32, null, pixels, stride);
                    made[i].Freeze();
                }
                return made;
            }
        }

        protected override void OnSourceInitialized(EventArgs e)
        {
            base.OnSourceInitialized(e);
            // 눌러도 쓰던 창의 포커스를 뺏지 않고 Alt+Tab 목록에서 제외
            const int NoActivate = 0x08000000, ToolWindow = 0x80;
            AddStyle(this, NoActivate | ToolWindow);
            Closing += KeepOpen;

            floor.Children.Add(image);
            Rect wide = StageArea(Area());
            OpenStage(wide.Left, Top, wide.Width);
            // 모니터 주사율에 맞춘 갱신. 창을 만드는 도중에도 불리므로 그리는 창까지 띄운 뒤 시작
            CompositionTarget.Rendering += (s, a) => Tick(((RenderingEventArgs)a).RenderingTime);
        }

        /// <summary>그리는 창 열기. 창 폭의 한도가 만들 때의 화면 크기로 정해지므로 폭이 바뀌면 새로 만들어 교체</summary>
        private void OpenStage(double left, double top, double width)
        {
            const int NoActivate = 0x08000000, ToolWindow = 0x80, ClickThrough = 0x20;
            Window old = stage;
            if (old != null) old.Content = null;
            var made = new Window
            {
                WindowStyle = WindowStyle.None,
                AllowsTransparency = true,
                Background = null,
                ResizeMode = ResizeMode.NoResize,
                Topmost = true,
                ShowInTaskbar = false,
                ShowActivated = false,
                Focusable = false,
                IsHitTestVisible = false,
                WindowStartupLocation = WindowStartupLocation.Manual,
                Left = left, Top = top, Width = width, Height = Height,
                Content = floor
            };
            made.SourceInitialized += (s, a) => AddStyle(made, NoActivate | ToolWindow | ClickThrough);
            made.Closing += KeepOpen;
            stage = made;
            stageWidth = width;
            made.Show();
            if (old == null) return;
            old.Closing -= KeepOpen;
            old.Close();
        }

        /// <summary>그리는 창이 덮을 범위. 옆 모니터로 넘어가는 동안에도 보이도록 강아지 폭만큼 넓히되 전체 화면 안으로 제한</summary>
        private Rect StageArea(Rect area)
        {
            double scale = DpiScale;
            System.Drawing.Rectangle all = WF.SystemInformation.VirtualScreen;
            double left = Math.Max(area.Left - Width, all.Left / scale), right = Math.Min(area.Right + Width, all.Right / scale);
            return new Rect(left, area.Top, Math.Max(Width, right - left), area.Height);
        }

        /// <summary>Alt+F4 로 강아지만 사라지지 않도록 막기. 설정의 종료에는 영향 없음</summary>
        private static void KeepOpen(object sender, System.ComponentModel.CancelEventArgs e) => e.Cancel = true;

        private static void AddStyle(Window window, int style)
        {
            const int ExStyle = -20;
            IntPtr handle = new WindowInteropHelper(window).Handle;
            SetWindowLong(handle, ExStyle, GetWindowLong(handle, ExStyle) | style);
        }

        /// <summary>화면 배율을 곱하고 나누며 생기는 끝자리 차이를 무시한 비교</summary>
        private static bool Near(double a, double b) => Math.Abs(a - b) < 0.01;

        private double DpiScale => VisualTreeHelper.GetDpi(this).DpiScaleX;

        /// <summary>강아지가 있는 모니터의 작업 영역</summary>
        private Rect Area()
        {
            double scale = DpiScale;
            var center = new System.Drawing.Point((int)((Left + Width / 2) * scale), (int)((Top + Height / 2) * scale));
            System.Drawing.Rectangle r = WF.Screen.FromPoint(center).WorkingArea;
            return new Rect(r.X / scale, r.Y / scale, r.Width / scale, r.Height / scale);
        }

        private void Tick(TimeSpan now)
        {
            // 주사율과 상관없이 초당 60번 진행. 절전 뒤에는 건너뛰기
            pending += Math.Min((now - last).TotalSeconds, 0.1) * 60;
            last = now;
            int count = (int)Math.Max(0, pending + 0.25);
            pending -= count;
            if (count > 0) Step(count);
        }

        private void Step(int count)
        {
            Rect area = Area();
            double scale = DpiScale;
            brain.Pace = DogBrain.PaceFor(Width, scale);
            for (int i = 0; i < count; i++)
                brain.Step(area.Left, area.Top, area.Right, area.Bottom, Width, Height, memo.IsVisible);
            if (frames != null && brain.Frame != shown)
            {
                shown = brain.Frame;
                image.Source = frames[shown];
            }
            mirror.ScaleX = brain.FacingLeft ? -1 : 1;
            double x = Math.Floor(brain.X * scale + 0.001) / scale, y = Math.Floor(brain.Y * scale + 0.001) / scale;
            // 위아래로 움직이거나 모니터가 바뀔 때만 그리는 창 이동
            Rect cover = StageArea(area);
            double left = cover.Left;
            if (!Near(stageWidth, cover.Width) && !reopening)
            {
                // 그리는 도중에는 창을 만들 수 없으므로 바로 다음 차례에 교체
                reopening = true;
                Dispatcher.BeginInvoke(new Action(() =>
                {
                    reopening = false;
                    OpenStage(left, y, cover.Width);
                }));
            }
            if (!Near(stage.Left, left)) stage.Left = left;
            if (!Near(stage.Top, y)) stage.Top = y;
            if (!Near(stage.Height, Height)) stage.Height = Height;
            shift.X = brain.X - left;
            if (brain.State == DogState.Held || (Near(Left, x) && Near(Top, y))) return;
            Left = x;
            Top = y;
            PlaceMemo();
        }

        private void Resize(double width)
        {
            Width = width;
            Height = width * 0.875;
            image.Width = Width;
            image.Height = Height;
            LoadFrames();
        }

        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
        {
            startMouse = WF.Cursor.Position;
            startOrigin = new Point(Left, Top);
            pressed = CaptureMouse();
            dragging = false;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (!pressed) return;
            System.Drawing.Point now = WF.Cursor.Position;
            double dx = (now.X - startMouse.X) / DpiScale, dy = (now.Y - startMouse.Y) / DpiScale;
            if (!dragging && Math.Abs(dx) + Math.Abs(dy) < 5) return;
            if (!dragging) brain.PickUp();
            dragging = true;
            Left = brain.X = startOrigin.X + dx;
            Top = brain.Y = startOrigin.Y + dy;
            PlaceMemo();
        }

        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
        {
            if (!pressed) return;
            bool wasDragging = dragging;
            ReleaseMouseCapture();
            if (!wasDragging) Toggle();
        }

        // 놓기, 다른 창의 마우스 가로채기를 한곳에서 처리
        protected override void OnLostMouseCapture(MouseEventArgs e)
        {
            pressed = false;
            if (!dragging) return;
            dragging = false;
            brain.Drop();
            SavePosition();
        }

        protected override void OnMouseRightButtonUp(MouseButtonEventArgs e) => ShowMenu(this);

        private void ShowMenu(UIElement target)
        {
            var menu = new ContextMenu();
            menu.Items.Add(Item("새 메모", false, () => OpenMemo(store.Add())));
            menu.Items.Add(Item("가만히 있기", brain.StayStill, () =>
            {
                brain.StayStill = !brain.StayStill;
                Settings.Set("StayStill", brain.StayStill ? 1 : 0);
                brain.SitDown();
                SavePosition();
            }));
            menu.Items.Add(FaceRow(menu));
            var sizes = new MenuItem { Header = "크기" };
            sizes.Items.Add(SizeItem("작게", 64));
            sizes.Items.Add(SizeItem("보통", 80));
            sizes.Items.Add(SizeItem("크게", 104));
            menu.Items.Add(sizes);
            menu.Items.Add(Item("윈도우 시작할 때 자동 실행", Settings.AutoStart, () => Settings.AutoStart = !Settings.AutoStart));
            menu.Items.Add(new Separator());
            menu.Items.Add(Item("종료", false, () =>
            {
                memo.HideMemo();
                Application.Current.Shutdown();
            }));
            // 다른 곳을 눌렀을 때 메뉴가 닫히도록 앞으로 가져오기
            SetForegroundWindow(new WindowInteropHelper(this).Handle);
            menu.PlacementTarget = target;
            menu.IsOpen = true;
        }

        private static MenuItem Item(object title, bool check, Action action)
        {
            var item = new MenuItem { Header = title, IsChecked = check };
            item.Click += (s, e) => action();
            return item;
        }

        /// <summary>표정 고르기 줄. 정면 얼굴을 나란히 표시</summary>
        private MenuItem FaceRow(ContextMenu menu)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal };
            row.Children.Add(new TextBlock { Text = "표정", VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 14, 0) });
            for (int i = 0; i < Faces.Length; i++) row.Children.Add(FaceButton(menu, i));
            // 키보드 선택은 다음 표정으로 전환
            return Item(row, false, () => ChangeFace((face + 1) % Faces.Length));
        }

        private Button FaceButton(ContextMenu menu, int index)
        {
            string name = Faces[index][0];
            var source = new BitmapImage();
            using (Stream stream = typeof(DogWindow).Assembly.GetManifestResourceStream("face-" + Faces[index][1] + ".png"))
            {
                source.BeginInit();
                source.CacheOption = BitmapCacheOption.OnLoad;
                source.StreamSource = stream;
                source.EndInit();
            }
            var picture = new Image { Source = source, Width = 46, Height = 46 };
            RenderOptions.SetBitmapScalingMode(picture, BitmapScalingMode.HighQuality);
            bool selected = face == index;
            var content = new StackPanel();
            content.Children.Add(picture);
            content.Children.Add(new TextBlock { Text = name, FontSize = 11, HorizontalAlignment = HorizontalAlignment.Center });
            var button = new Button
            {
                Content = content,
                Margin = new Thickness(0, 2, 6, 2),
                Padding = new Thickness(2),
                BorderThickness = new Thickness(2),
                BorderBrush = selected ? SystemColors.HighlightBrush : Brushes.Transparent,
                Background = Brushes.Transparent
            };
            System.Windows.Automation.AutomationProperties.SetName(button, name);
            button.Click += (s, e) =>
            {
                menu.IsOpen = false;
                ChangeFace(index);
            };
            return button;
        }

        private void ChangeFace(int index)
        {
            face = index;
            Settings.Set("Face", index);
            LoadFrames();
        }

        private MenuItem SizeItem(string title, double width) => Item(title, Math.Abs(Width - width) < 2, () =>
        {
            Resize(width);
            Settings.Set("Width", width);
            PlaceMemo();
        });

        private void SavePosition()
        {
            Settings.Set("X", brain.X);
            Settings.Set("Y", brain.Y);
        }

        private void Toggle()
        {
            if (memo.IsVisible) memo.HideMemo(); else OpenMemo(null);
        }

        public void OpenMemo(Memo target)
        {
            brain.SitDown();
            memo.ShowMemo(target);
            PlaceMemo();
        }

        /// <summary>강아지 옆 빈 공간이 넓은 쪽에 메모 창 배치</summary>
        private void PlaceMemo()
        {
            // 직접 옮긴 창은 닫을 때까지 그 자리 유지
            if (!memo.IsVisible || memo.Moved) return;
            Rect area = Area();
            bool onLeft = Left + Width / 2 > area.Left + area.Width / 2;
            memo.Left = onLeft ? Left - memo.Width - 6 : Left + Width + 6;
            memo.Top = Math.Max(area.Top, Math.Min(Top + Height - memo.Height, area.Bottom - memo.Height));
        }
    }
}
