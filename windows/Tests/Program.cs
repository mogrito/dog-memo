using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using DogMemo;

static class Program
{
    static void Check(bool ok, string name)
    {
        Console.WriteLine((ok ? "PASS " : "FAIL ") + name);
        if (!ok) Environment.Exit(1);
    }

    static void Main()
    {
        Console.OutputEncoding = System.Text.Encoding.UTF8;
        string dir = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"));
        var store = new MemoStore(dir);
        Memo memo = store.Add();
        store.Update(memo, "\r\n장보기\r\n우유, 달걀");
        store.Save();
        store.Update(memo, "\r\n장보기\r\n우유, 식빵");
        store.Save();
        Memo loaded = new MemoStore(dir).Sorted.Single();
        Check(loaded.Text == "\r\n장보기\r\n우유, 식빵" && loaded.Title == "장보기" && loaded.Preview == "우유, 식빵", "저장 후 다시 읽기");
        Check(store.Search("식빵").Count() == 1 && store.Search("없는말").Count() == 0 && store.Search("").Count() == 1, "검색");
        Memo english = store.Add();
        store.Update(english, "제목\r\n둘째 줄\r\nBig Milk");
        Check(store.Search("milk").Single().PreviewFor("milk") == "Big Milk", "대소문자 구분 없는 검색과 미리보기");
        store.Delete(english);
        store.Delete(memo);
        Check(new MemoStore(dir).Count == 0, "삭제 저장");
        store.UndoDelete();
        Check(new MemoStore(dir).Count == 1, "삭제 되돌리기");
        store.Add();
        store.RemoveBlanks();
        Check(store.Count == 1 && store.Error == null, "빈 메모 정리");

        var dog = new DogBrain { X = 500, Y = 680 };
        var seen = new HashSet<DogState>();
        bool inside = true;
        for (int i = 0; i < 200000; i++)
        {
            dog.Step(100, 50, 1100, 750, 80, 70, false);
            seen.Add(dog.State);
            inside &= dog.X >= 100 && dog.X <= 1020 && dog.Y == 680 && dog.Frame >= 0 && dog.Frame < DogBrain.FrameCount;
        }
        Check(seen.Count == 3 && inside, "걷기, 앉기, 잠자기와 화면 안 이동");
        dog.PickUp(); dog.Y = 200; dog.Drop();
        for (int i = 0; i < 120; i++) dog.Step(100, 50, 1100, 750, 80, 70, false);
        Check(dog.Y == 680, "놓으면 바닥으로 착지");
        double x = dog.X;
        for (int i = 0; i < 5000; i++) dog.Step(100, 50, 1100, 750, 80, 70, true);
        Check(dog.X == x && dog.State == DogState.Sit, "메모를 열면 앉아서 대기");
        bool steady = true;
        foreach (double width in new[] { 64.0, 80, 104 })
            foreach (double scale in new[] { 1, 1.25, 1.5, 2 })
            {
                double ticks = 1 / (DogBrain.PaceFor(width, scale) * scale);
                steady &= Math.Abs(ticks - Math.Round(ticks)) < 1e-9 && ticks >= 1;
            }
        Check(steady, "떨림 없는 걸음 간격");
    }
}
