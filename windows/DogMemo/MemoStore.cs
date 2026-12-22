using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace DogMemo
{
    public sealed class Memo
    {
        public string Id = Guid.NewGuid().ToString("N");
        public string Text = "";
        public DateTime UpdatedAt = DateTime.Now;
        public bool Dirty;

        private string[] Lines =>
            Text.Split('\r', '\n').Select(line => line.Trim()).Where(line => line.Length > 0).ToArray();
        public bool IsBlank => Lines.Length == 0;
        public string Title => Lines.FirstOrDefault() ?? "새 메모";
        public string Preview => Lines.Skip(1).FirstOrDefault() ?? "";

        public static bool Has(string text, string query) =>
            CultureInfo.CurrentCulture.CompareInfo.IndexOf(text, query, CompareOptions.IgnoreCase) >= 0;

        /// <summary>검색 중이면 검색어가 든 줄, 아니면 둘째 줄</summary>
        public string PreviewFor(string query) =>
            query.Length == 0 || Has(Title, query) ? Preview : Lines.FirstOrDefault(line => Has(line, query)) ?? Preview;
    }

    /// <summary>메모 1건을 txt 파일 1개로 저장</summary>
    public sealed class MemoStore
    {
        private readonly string directory;
        private readonly List<Memo> memos = new List<Memo>();

        public Memo LastDeleted { get; private set; }
        public string Error { get; private set; }
        public IEnumerable<Memo> Sorted => memos.OrderByDescending(memo => memo.UpdatedAt);
        public int Count => memos.Count;
        public IEnumerable<Memo> Search(string query) =>
            query.Length == 0 ? Sorted : Sorted.Where(memo => Memo.Has(memo.Text, query));

        public MemoStore(string directory)
        {
            this.directory = directory;
            Try("메모를 읽지 못했습니다", () =>
            {
                Directory.CreateDirectory(directory);
                foreach (string path in Directory.GetFiles(directory, "*.txt"))
                {
                    // 읽지 못한 파일은 건너뛰고 원본 유지
                    Try("읽지 못한 메모가 있습니다", () => memos.Add(new Memo
                    {
                        Id = Path.GetFileNameWithoutExtension(path),
                        Text = File.ReadAllText(path, Encoding.UTF8),
                        UpdatedAt = File.GetLastWriteTime(path)
                    }));
                }
            });
        }

        private string PathOf(Memo memo) => Path.Combine(directory, memo.Id + ".txt");

        private bool Try(string message, Action action)
        {
            try { action(); return true; }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException)
            {
                Error = message;
                return false;
            }
        }

        public Memo Add()
        {
            var memo = new Memo();
            memos.Add(memo);
            return memo;
        }

        public void Update(Memo memo, string text)
        {
            if (memo.Text == text) return;
            memo.Text = text;
            memo.UpdatedAt = DateTime.Now;
            memo.Dirty = true;
        }

        public void Save()
        {
            bool ok = true;
            foreach (Memo memo in memos.Where(memo => memo.Dirty && !memo.IsBlank))
            {
                ok &= Try("메모를 저장하지 못했습니다", () =>
                {
                    // 쓰는 도중 꺼져도 이전 내용이 남도록 임시 파일을 거쳐 교체
                    string path = PathOf(memo), temp = path + ".tmp";
                    using (var file = new FileStream(temp, FileMode.Create, FileAccess.Write))
                    using (var writer = new StreamWriter(file, new UTF8Encoding(true)))
                    {
                        writer.Write(memo.Text);
                        writer.Flush();
                        // 전원이 갑자기 꺼져도 빈 파일로 바뀌지 않도록 디스크까지 기록한 뒤 교체
                        file.Flush(true);
                    }
                    if (File.Exists(path)) File.Replace(temp, path, null); else File.Move(temp, path);
                    memo.Dirty = false;
                });
            }
            if (ok && memos.Any(memo => !memo.Dirty)) Error = null;
        }

        public void Delete(Memo memo)
        {
            if (!Try("메모를 삭제하지 못했습니다", () => File.Delete(PathOf(memo)))) return;
            memos.Remove(memo);
            if (!memo.IsBlank) LastDeleted = memo;
        }

        public void UndoDelete()
        {
            if (LastDeleted == null) return;
            LastDeleted.Dirty = true;
            memos.Add(LastDeleted);
            LastDeleted = null;
            Save();
        }

        public void RemoveBlanks()
        {
            foreach (Memo memo in memos.Where(memo => memo.IsBlank).ToList()) Delete(memo);
        }
    }
}
