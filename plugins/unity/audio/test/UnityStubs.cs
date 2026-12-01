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
