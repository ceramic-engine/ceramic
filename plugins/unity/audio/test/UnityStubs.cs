// What the audio engine uses of Unity, for a build with plain .NET: the
// Burst attributes do nothing there.
using System;

namespace Unity.Burst
{
    [AttributeUsage(AttributeTargets.All)]
    public class BurstCompileAttribute : Attribute
    {
        public bool CompileSynchronously { get; set; }
    }

    [AttributeUsage(AttributeTargets.All)]
    public class BurstDiscardAttribute : Attribute
    {
    }
}

namespace Unity.Profiling.LowLevel.Unsafe
{
    public static class ProfilerUnsafeUtility
    {
        public struct TimestampConversionRatio
        {
            public long Numerator;
            public long Denominator;
        }

        public static long Timestamp => System.Diagnostics.Stopwatch.GetTimestamp();

        public static TimestampConversionRatio TimestampToNanosecondsConversionRatio =>
            new TimestampConversionRatio { Numerator = 1000000000, Denominator = System.Diagnostics.Stopwatch.Frequency };
    }
}
