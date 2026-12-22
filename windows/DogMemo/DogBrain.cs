using System;

namespace DogMemo
{
    public enum DogState { Walk, Sit, Sleep, Held, Fall }

    /// <summary>강아지 움직임 계산. 좌표는 창 왼쪽 위 기준, 초당 60회 호출</summary>
    public sealed class DogBrain
    {
        public const int FrameCount = 238;
        private readonly Random random = new Random();
        private int tick;
        /// <summary>자세를 바꾸는 중간 동작의 첫 그림, 장수, 재생 방향</summary>
        private int moveFirst, moveCount, moveStep = 1;
        private int remaining = 180;
        private double speedY;

        public DogState State = DogState.Sit;
        public double X, Y;
        public bool FacingLeft, StayStill;
        /// <summary>한 번에 걷는 거리. 화면 픽셀에 딱 맞아야 걸음이 떨리지 않음</summary>
        public double Pace = 1.0 / 3;

        /// <summary>화면 픽셀 하나를 항상 같은 횟수에 나눠 걷는 속도</summary>
        public static double PaceFor(double width, double scale) =>
            1 / (Math.Max(1, Math.Round(1 / (width * 0.0036 * scale), MidpointRounding.AwayFromZero)) * scale);

        /// <summary>중간 동작이 끝난 뒤 지난 시간. 음수면 중간 동작 재생 중</summary>
        private int Time => tick - moveCount * 3;

        private void Enter(DogState next)
        {
            if (next == DogState.Sit && (State == DogState.Walk || State == DogState.Fall)) Move(220, 8, 1);
            else if (next == DogState.Walk && State == DogState.Sit) Move(227, 8, -1);
            else if (next == DogState.Sleep && State == DogState.Sit) Move(228, 10, 1);
            else if (next == DogState.Sit && State == DogState.Sleep) Move(237, 10, -1);
            else Move(0, 0, 1);
            State = next;
            tick = 0;
        }

        private void Move(int first, int count, int step) { moveFirst = first; moveCount = count; moveStep = step; }

        public void PickUp() => Enter(DogState.Held);

        public void Drop()
        {
            speedY = 0;
            if (StayStill) Rest(180); else Enter(DogState.Fall);
        }

        public void SitDown()
        {
            if (State != DogState.Held && State != DogState.Fall) Rest(180);
        }

        private void Rest(int ticks) 
        {
            if (State != DogState.Sit) Enter(DogState.Sit);
            remaining = ticks;
        }

        public void Step(double left, double top, double right, double bottom, double width, double height, bool memoOpen)
        {
            tick++;
            double maxX = Math.Max(left, right - width), floor = bottom - height;
            switch (State)
            {
                case DogState.Held:
                    return;
                case DogState.Fall:
                    speedY += 0.3;
                    Y += speedY;
                    if (Y >= floor) { Y = floor; Rest(120); }
                    break;
                case DogState.Walk:
                    if (Time >= 0) X += (FacingLeft ? -1 : 1) * Pace;
                    if (X <= left) FacingLeft = false; else if (X >= maxX) FacingLeft = true;
                    Next(memoOpen);
                    break;
                default:
                    if (memoOpen && State == DogState.Sleep) Rest(180);
                    Next(memoOpen);
                    break;
            }
            X = Math.Min(Math.Max(X, left), maxX);
            if (State != DogState.Fall) Y = StayStill ? Math.Max(Math.Min(Y, floor), top) : floor;
        }

        private void Next(bool memoOpen)
        {
            remaining--;
            if ((memoOpen || StayStill) && State == DogState.Walk) Rest(180);
            if (remaining > 0 || !CanChange) return;
            if (memoOpen) { Rest(180); return; }
            // 걷거나 자다가는 먼저 앉기
            if (State != DogState.Sit) { Rest(random.Next(120, 421)); return; }
            int pick = random.Next(20);
            if (pick < 15 && !StayStill)
            {
                Enter(DogState.Walk);
                remaining = random.Next(240, 841);
                if (random.Next(3) == 0) FacingLeft = !FacingLeft;
            }
            else if (pick < 18) Rest(random.Next(240, 601));
            else { Enter(DogState.Sleep); remaining = random.Next(600, 1801); }
        }

        /// <summary>그림이 튀지 않고 다음 자세로 이어지는 순간</summary>
        private bool CanChange
        {
            get
            {
                int now = Time, turn = now % 640;
                switch (State)
                {
                    case DogState.Walk: return now >= 0 && now % 72 == 0;
                    case DogState.Sit: return now > 0 && (turn == 128 || turn == 256 || turn == 384);
                    default: return now >= 0 && now % 240 == 0;
                }
            }
        }

        /// <summary>art/draw.swift 의 frames 순서</summary>
        public int Frame
        {
            get
            {
                int now = Time;
                if (now < 0) return moveFirst + tick / 3 * moveStep;
                switch (State)
                {
                    case DogState.Walk: return now / 2 % 36;
                    case DogState.Sit:
                        // 옆을 세 바퀴, 이쪽을 두 바퀴 보며 바퀴 첫머리에서 고개 돌리기와 깜빡임
                        int round = now / 128 % 5, i = now / 2 % 64;
                        if (round == 0 && now >= 640 && i < 8) return 184 + i;
                        if (round == 3 && i < 8) return 176 + i;
                        if (round == 1 && i < 6) return 164 + i;
                        if (round == 4 && i < 6) return 170 + i;
                        return (round < 3 ? 36 : 100) + i;
                    case DogState.Sleep: return 192 + now / 15 % 16;
                    default: return 208 + now / 4 % 12;
                }
            }
        }
    }
}
