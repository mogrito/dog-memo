using System;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace DogMemo
{
    /// <summary>메모 목록과 편집 창</summary>
    public sealed class MemoWindow : Window
    {
        private static readonly Brush Paper = Color(0xFF, 0xF9, 0xED), Hover = Color(0xF6, 0xE8, 0xCF);
        private static readonly Brush Ink = Color(0x43, 0x32, 0x28), Faint = Color(0x7D, 0x6A, 0x5B), Line = Color(0xE8, 0xD8, 0xBD);

        private readonly MemoStore store;
        private readonly DockPanel root = new DockPanel();
        private readonly DispatcherTimer saveTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
        private readonly TextBlock error = new TextBlock
        {
            Foreground = Brushes.Firebrick, Margin = new Thickness(12, 6, 12, 8), TextWrapping = TextWrapping.Wrap
        };
        private Memo open;
        private string query = "";
        public bool Moved { get; private set; }
        private TextBox searchBox;
        public Action<UIElement> SettingsRequested = target => { };

        public MemoWindow(MemoStore store)
        {
            this.store = store;
            Title = "메모";
            Width = 320;
            Height = 420;
            MinWidth = 240;
            MinHeight = 260;
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            ResizeMode = ResizeMode.CanResizeWithGrip;
            ShowInTaskbar = false;
            Topmost = true;
            WindowStartupLocation = WindowStartupLocation.Manual;
            // 사용자가 윈도우에 설정한 글꼴 사용, 바꾸면 바로 반영
            SetResourceReference(FontFamilyProperty, SystemFonts.MessageFontFamilyKey);
            FontSize = 13;
            Foreground = Ink;
            Content = new Border
            {
                Background = Paper, BorderBrush = Line, BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14), Child = root
            };
            saveTimer.Tick += (s, e) => { saveTimer.Stop(); Save(); };
        }

        private static Brush Color(byte r, byte g, byte b)
        {
            var brush = new SolidColorBrush(System.Windows.Media.Color.FromRgb(r, g, b));
            brush.Freeze();
            return brush;
        }

        public void ShowMemo(Memo memo)
        {
            open = memo;
            Render();
            Show();
            Activate();
        }

        public void HideMemo()
        {
            open = null;
            Moved = false;
            query = "";
            Tidy();
            Hide();
        }

        protected override void OnClosing(CancelEventArgs e)
        {
            // Alt+F4 는 창 숨기기로 처리
            if (Application.Current != null && !Dispatcher.HasShutdownStarted) e.Cancel = true;
            HideMemo();
        }

        private void Save()
        {
            store.Save();
            ShowError();
        }

        private void ShowError()
        {
            error.Text = store.Error ?? "";
            error.Visibility = store.Error == null ? Visibility.Collapsed : Visibility.Visible;
        }

        private void Tidy()
        {
            saveTimer.Stop();
            store.RemoveBlanks();
            store.Save();
        }

        private void Open(Memo memo) { open = memo; Render(); }

        private void Back() { open = null; Tidy(); Render(); }

        protected override void OnPreviewKeyDown(KeyEventArgs e)
        {
            // 한글 조합 중 Esc 는 ImeProcessed 로 들어와 여기서 제외
            if (e.Key == Key.Escape)
            {
                if (open != null) Back();
                else if (query.Length > 0) { query = ""; Render(); }
                else HideMemo();
                e.Handled = true;
            }
            else if (e.Key == Key.N && Keyboard.Modifiers == ModifierKeys.Control)
            {
                Tidy();
                Open(store.Add());
                e.Handled = true;
            }
            else if (e.Key == Key.F && Keyboard.Modifiers == ModifierKeys.Control)
            {
                if (open != null) Back();
                searchBox?.Focus();
                e.Handled = true;
            }
            base.OnPreviewKeyDown(e);
        }

        private void Render()
        {
            root.Children.Clear();
            searchBox = null;
            Dock(error, System.Windows.Controls.Dock.Bottom);
            ShowError();
            if (open == null) RenderList(); else RenderEditor(open);
        }

        private void Dock(UIElement element, Dock side)
        {
            DockPanel.SetDock(element, side);
            root.Children.Add(element);
        }

        private static Button Flat(object content, Action action)
        {
            var template = new ControlTemplate(typeof(Button));
            var border = new FrameworkElementFactory(typeof(Border));
            border.SetValue(Border.CornerRadiusProperty, new CornerRadius(8));
            border.SetValue(Border.PaddingProperty, new Thickness(8, 6, 8, 6));
            border.SetBinding(Border.BackgroundProperty, new Binding("Background") { RelativeSource = RelativeSource.TemplatedParent });
            border.AppendChild(new FrameworkElementFactory(typeof(ContentPresenter)));
            template.VisualTree = border;
            var button = new Button
            {
                Content = content, Template = template, Background = Brushes.Transparent, Foreground = Ink, Cursor = Cursors.Hand
            };
            button.MouseEnter += (s, e) => button.Background = Hover;
            button.MouseLeave += (s, e) => button.Background = Brushes.Transparent;
            button.Click += (s, e) => action();
            return button;
        }

        private void Header(UIElement left, UIElement right)
        {
            var bar = new DockPanel { LastChildFill = false };
            // 머리글을 끌어 창 이동. 투명 배경이 있어야 빈 곳에서도 마우스 인식
            var handle = new Border { Background = Brushes.Transparent, Padding = new Thickness(8, 8, 8, 6), Child = bar };
            handle.MouseLeftButtonDown += (s, e) =>
            {
                Moved = true;
                if (e.ButtonState == MouseButtonState.Pressed) DragMove();
            };
            DockPanel.SetDock(left, System.Windows.Controls.Dock.Left);
            DockPanel.SetDock(right, System.Windows.Controls.Dock.Right);
            // 오른쪽 끝부터 닫기, 설정 순서로 배치
            bar.Children.Add(Icon("\uE711", "닫기", 12, button => HideMemo()));
            bar.Children.Add(Icon("\uE713", "설정", 14, button => SettingsRequested(button)));
            bar.Children.Add(left);
            bar.Children.Add(right);
            Dock(handle, System.Windows.Controls.Dock.Top);
            Dock(new Border { Height = 1, Background = Line }, System.Windows.Controls.Dock.Top);
        }

        private static Button Icon(string glyph, string name, double size, Action<Button> action)
        {
            Button button = null;
            button = Flat(new TextBlock { Text = glyph, FontFamily = new FontFamily("Segoe MDL2 Assets"), FontSize = size }, () => action(button));
            button.ToolTip = name;
            System.Windows.Automation.AutomationProperties.SetName(button, name);
            button.VerticalAlignment = VerticalAlignment.Center;
            DockPanel.SetDock(button, System.Windows.Controls.Dock.Right);
            return button;
        }

        private void RenderList()
        {
            Header(new TextBlock { Text = "메모", FontSize = 15, FontWeight = FontWeights.Bold, Margin = new Thickness(8, 5, 0, 5) },
                Flat("+ 새 메모", () => Open(store.Add())));
            if (store.LastDeleted != null)
            {
                var undo = new DockPanel { Margin = new Thickness(12, 4, 8, 8), LastChildFill = false };
                Button button = Flat("되돌리기", () => { store.UndoDelete(); Render(); });
                DockPanel.SetDock(button, System.Windows.Controls.Dock.Right);
                undo.Children.Add(new TextBlock { Text = "메모를 삭제했습니다", Foreground = Faint, VerticalAlignment = VerticalAlignment.Center });
                undo.Children.Add(button);
                Dock(undo, System.Windows.Controls.Dock.Bottom);
            }
            if (store.Count == 0)
            {
                root.Children.Add(new TextBlock
                {
                    Text = "아직 메모가 없습니다", Foreground = Faint,
                    HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center
                });
                return;
            }
            var list = new StackPanel { Margin = new Thickness(6) };
            Dock(SearchField(list), System.Windows.Controls.Dock.Top);
            FillList(list);
            root.Children.Add(new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        }

        private void FillList(StackPanel list)
        {
            list.Children.Clear();
            foreach (Memo memo in store.Search(query.Trim())) list.Children.Add(Row(memo));
            if (list.Children.Count == 0)
            {
                list.Children.Add(new TextBlock
                {
                    Text = "찾는 메모가 없습니다", Foreground = Faint, Margin = new Thickness(0, 40, 0, 0),
                    HorizontalAlignment = HorizontalAlignment.Center
                });
            }
        }

        private UIElement SearchField(StackPanel list)
        {
            var hint = new TextBlock
            {
                Text = "메모 검색", Foreground = Faint, IsHitTestVisible = false, Margin = new Thickness(3, 0, 0, 0),
                Visibility = query.Length == 0 ? Visibility.Visible : Visibility.Collapsed
            };
            var box = new TextBox
            {
                Text = query, BorderThickness = new Thickness(0), Background = Brushes.Transparent, Foreground = Ink, CaretBrush = Ink
            };
            System.Windows.Automation.AutomationProperties.SetName(box, "메모 검색");
            // 입력 칸은 그대로 두고 목록만 갱신
            box.TextChanged += (s, e) =>
            {
                query = box.Text;
                hint.Visibility = query.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
                FillList(list);
            };
            searchBox = box;
            var grid = new Grid();
            grid.Children.Add(hint);
            grid.Children.Add(box);
            return new Border
            {
                Background = Hover, CornerRadius = new CornerRadius(8), Padding = new Thickness(7, 6, 7, 6),
                Margin = new Thickness(10, 10, 10, 0), Child = grid
            };
        }

        private UIElement Row(Memo memo)
        {
            string date = memo.UpdatedAt.Date == DateTime.Today ? memo.UpdatedAt.ToString("HH:mm") : memo.UpdatedAt.ToString("M월 d일");
            var text = new StackPanel();
            text.Children.Add(new TextBlock { Text = memo.Title, FontWeight = FontWeights.SemiBold, TextTrimming = TextTrimming.CharacterEllipsis });
            text.Children.Add(new TextBlock
            {
                Text = date + "  " + memo.PreviewFor(query.Trim()), FontSize = 11.5, Foreground = Faint,
                Margin = new Thickness(0, 3, 0, 0), TextTrimming = TextTrimming.CharacterEllipsis
            });
            var row = new DockPanel();
            Button delete = Flat("삭제", () => { store.Delete(memo); Render(); });
            delete.FontSize = 11.5;
            delete.Opacity = 0;
            delete.VerticalAlignment = VerticalAlignment.Center;
            delete.GotKeyboardFocus += (s, e) => delete.Opacity = 1;
            delete.LostKeyboardFocus += (s, e) => delete.Opacity = 0;
            row.MouseEnter += (s, e) => delete.Opacity = 1;
            row.MouseLeave += (s, e) => delete.Opacity = 0;
            DockPanel.SetDock(delete, System.Windows.Controls.Dock.Right);
            row.Children.Add(delete);
            Button title = Flat(text, () => Open(memo));
            System.Windows.Automation.AutomationProperties.SetName(title, memo.Title);
            row.Children.Add(title);
            return row;
        }

        private void RenderEditor(Memo memo)
        {
            Header(Flat("< 목록", Back), Flat("삭제", () => { open = null; store.Delete(memo); Tidy(); Render(); }));
            var box = new TextBox
            {
                Text = memo.Text, AcceptsReturn = true, AcceptsTab = true, TextWrapping = TextWrapping.Wrap,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto, BorderThickness = new Thickness(0),
                Background = Brushes.Transparent, Foreground = Ink, CaretBrush = Ink, FontSize = 14, Margin = new Thickness(10)
            };
            box.TextChanged += (s, e) =>
            {
                store.Update(memo, box.Text);
                saveTimer.Stop();
                saveTimer.Start();
            };
            root.Children.Add(box);
            box.CaretIndex = box.Text.Length;
            Dispatcher.BeginInvoke(new Action(() => box.Focus()), DispatcherPriority.Input);
        }
    }
}
