using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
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
        private readonly BitmapSource[] frames = new BitmapSource[24];
        private readonly Image image = new Image { Stretch = Stretch.Fill };
        private readonly ScaleTransform mirror = new ScaleTransform(1, 1);
        private readonly DispatcherTimer timer = new DispatcherTimer(DispatcherPriority.Render);
        private readonly WF.NotifyIcon tray = new WF.NotifyIcon();
        private System.Drawing.Point startMouse;
        private Point startOrigin;
        private bool pressed, dragging;
        private int shown = -1;

        public DogWindow(MemoStore store)
        {
            this.store = store;
            memo = new MemoWindow(store) { SettingsRequested = ShowMenu };
            Title = "메모";
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            ResizeMode = ResizeMode.NoResize;
            Topmost = true;
            ShowInTaskbar = false;
            ShowActivated = false;
            WindowStartupLocation = WindowStartupLocation.Manual;
            LoadFrames();
            image.RenderTransformOrigin = new Point(0.5, 0.5);
            image.RenderTransform = mirror;
            RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
            Content = image;
            Resize(Settings.Get("Width", 80));

            Rect area = SystemParameters.WorkArea;
            brain.StayStill = Settings.Get("StayStill", 0) == 1;
            brain.X = brain.StayStill ? Settings.Get("X", area.Left + area.Width / 2) : area.Left + area.Width / 2;
            brain.Y = brain.StayStill ? Settings.Get("Y", area.Bottom - Height) : area.Bottom - Height;
            Left = brain.X;
            Top = brain.Y;

            AddTrayIcon();
            timer.Interval = TimeSpan.FromMilliseconds(33);
            timer.Tick += (s, e) => Step();
            timer.Start();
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

        private void LoadFrames()
        {
            using (Stream stream = typeof(DogWindow).Assembly.GetManifestResourceStream("dog.png"))
            {
                BitmapSource sheet = BitmapFrame.Create(stream, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
                for (int i = 0; i < frames.Length; i++)
                {
                    frames[i] = new CroppedBitmap(sheet, new Int32Rect(i % 8 * 288, i / 8 * 252, 288, 252));
                    frames[i].Freeze();
                }
            }
        }

        protected override void OnSourceInitialized(EventArgs e)
        {
            base.OnSourceInitialized(e);
            // 눌러도 쓰던 창의 포커스를 뺏지 않고 Alt+Tab 목록에서 제외
            const int ExStyle = -20, NoActivate = 0x08000000, ToolWindow = 0x80;
            IntPtr handle = new WindowInteropHelper(this).Handle;
            SetWindowLong(handle, ExStyle, GetWindowLong(handle, ExStyle) | NoActivate | ToolWindow);
        }

        private double DpiScale => PresentationSource.FromVisual(this)?.CompositionTarget?.TransformToDevice.M11 ?? 1;

        /// <summary>강아지가 있는 모니터의 작업 영역</summary>
        private Rect Area()
        {
            double scale = DpiScale;
            var center = new System.Drawing.Point((int)((Left + Width / 2) * scale), (int)((Top + Height / 2) * scale));
            System.Drawing.Rectangle r = WF.Screen.FromPoint(center).WorkingArea;
            return new Rect(r.X / scale, r.Y / scale, r.Width / scale, r.Height / scale);
        }

        private void Step()
        {
            Rect area = Area();
            brain.Step(area.Left, area.Top, area.Right, area.Bottom, Width, Height, memo.IsVisible);
            if (brain.Frame != shown)
            {
                shown = brain.Frame;
                image.Source = frames[shown];
            }
            mirror.ScaleX = brain.FacingLeft ? -1 : 1;
            if (brain.State == DogState.Held || (Left == brain.X && Top == brain.Y)) return;
            Left = brain.X;
            Top = brain.Y;
            PlaceMemo();
        }

        private void Resize(double width)
        {
            Width = width;
            Height = width * 0.875;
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

        private static MenuItem Item(string title, bool check, Action action)
        {
            var item = new MenuItem { Header = title, IsChecked = check };
            item.Click += (s, e) => action();
            return item;
        }

        private MenuItem SizeItem(string title, double width) => Item(title, Width == width, () =>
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
            if (!memo.IsVisible) return;
            Rect area = Area();
            bool onLeft = Left + Width / 2 > area.Left + area.Width / 2;
            memo.Left = onLeft ? Left - memo.Width - 6 : Left + Width + 6;
            memo.Top = Math.Max(area.Top, Math.Min(Top + Height - memo.Height, area.Bottom - memo.Height));
        }
    }
}
