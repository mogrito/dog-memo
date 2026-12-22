using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using Microsoft.Win32;

namespace DogMemo
{
    public static class Program
    {
        [STAThread]
        public static void Main(string[] args)
        {
            using (var mutex = new Mutex(true, "DogMemo.SingleInstance", out bool first))
            {
                if (!first) return;
                string data = Environment.GetEnvironmentVariable("DOG_MEMO_DIR")
                    ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "DogMemo");
                var store = new MemoStore(Path.Combine(data, "memos"));
                var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                app.Exit += (s, e) => store.Save();
                app.SessionEnding += (s, e) => store.Save();
                bool failed = false;
                app.DispatcherUnhandledException += (s, e) =>
                {
                    // 안내 창이 떠 있는 동안 이어지는 오류는 다시 알리지 않음
                    if (failed) { e.Handled = true; return; }
                    failed = true;
                    store.Save();
                    MessageBox.Show("문제가 생겨 종료합니다. 쓰던 메모는 저장했습니다.\n\n" + e.Exception.Message, "메모");
                    e.Handled = true;
                    app.Shutdown(1);
                };
                var dog = new DogWindow(store);
                dog.Show();
                if (args.Contains("--open")) dog.OpenMemo(null);
                app.Run();
            }
        }
    }

    /// <summary>사용자별 설정과 자동 실행 등록</summary>
    public static class Settings
    {
        private const string AppKey = @"Software\DogMemo";
        private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

        public static double Get(string name, double fallback)
        {
            using (RegistryKey key = Registry.CurrentUser.OpenSubKey(AppKey))
                return key?.GetValue(name) is int value ? value : fallback;
        }

        public static void Set(string name, double value)
        {
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(AppKey)) key.SetValue(name, (int)value);
        }

        public static bool AutoStart
        {
            get { using (RegistryKey key = Registry.CurrentUser.OpenSubKey(RunKey)) return key?.GetValue("DogMemo") != null; }
            set
            {
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (value) key.SetValue("DogMemo", "\"" + System.Reflection.Assembly.GetExecutingAssembly().Location + "\"");
                    else key.DeleteValue("DogMemo", false);
                }
            }
        }
    }
}
