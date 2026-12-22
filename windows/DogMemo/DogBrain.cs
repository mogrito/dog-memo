using System;

namespace DogMemo
{
    public enum DogState { Walk, Sit, Sleep, Held, Fall }

    /// <summary>강아지 움직임 계산. 좌표는 창 왼쪽 위 기준, 초당 약 30회 호출</summary>
    public sealed class DogBrain
    {
        private readonly Random random = new Random();
        private int tick;
        private int remaining = 90;
        private double speedY;

        public DogState State = DogState.Sit;
        public double X, Y;
        public bool FacingLeft, StayStill;

        public void PickUp() { State = DogState.Held; tick = 0; }

        public void Drop()
        {
            speedY = 0;
            if (StayStill) Rest(90); else State = DogState.Fall;
        }

        public void SitDown()
        {
            if (State != DogState.Held && State != DogState.Fall) Rest(90);
        }

        private void Rest(int ticks) { State = DogState.Sit; tick = 0; remaining = ticks; }

        public void Step(double left, double top, double right, double bottom, double width, double height, bool memoOpen)
        {
            tick++;
            double maxX = Math.Max(left, right - width), floor = bottom - height;
            switch (State)
            {
                case DogState.Held:
                    return;
                case DogState.Fall:
                    speedY += 1.2;
                    Y += speedY;
                    if (Y >= floor) { Y = floor; Rest(60); }
                    break;
                case DogState.Walk:
                    X += (FacingLeft ? -1 : 1) * width * 0.013;
                    if (X <= left) FacingLeft = false; else if (X >= maxX) FacingLeft = true;
                    Next(memoOpen);
                    break;
                default:
                    if (memoOpen && State == DogState.Sleep) Rest(90);
                    Next(memoOpen);
                    break;
            }
            X = Math.Min(Math.Max(X, left), maxX);
            if (State != DogState.Fall) Y = StayStill ? Math.Max(Math.Min(Y, floor), top) : floor;
        }

        private void Next(bool memoOpen)
        {
            remaining--;
            if ((memoOpen || StayStill) && State == DogState.Walk) Rest(90);
            if (remaining > 0) return;
            if (memoOpen) { Rest(90); return; }
            tick = 0;
            int pick = random.Next(10);
            if (pick < 5 && !StayStill)
            {
                State = DogState.Walk;
                remaining = random.Next(90, 301);
                if (random.Next(3) == 0) FacingLeft = !FacingLeft;
            }
            else if (pick >= 5 && pick < 8) Rest(random.Next(120, 301));
            else { State = DogState.Sleep; remaining = random.Next(300, 901); }
        }

        /// <summary>art/draw.swift 의 frames 순서</summary>
        public int Frame
        {
            get
            {
                switch (State)
                {
                    case DogState.Walk: return tick / 3 % 8;
                    case DogState.Sit:
                        int start = tick % 240 > 170 ? 13 : 8;
                        return tick % 110 > 105 ? start + 4 : start + tick / 5 % 4;
                    case DogState.Sleep: return 18 + tick / 20 % 4;
                    default: return 22 + tick / 6 % 2;
                }
            }
        }
    }
}
