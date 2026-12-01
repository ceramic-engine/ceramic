using System;
using System.Globalization;
using Reflaxe.Burst;

// Runs the worklets compiled to Burst C# as plain .NET code and prints the
// samples they give (see ../check.sh).
unsafe static class Program
{
    static int Main()
    {
        double* buf = (double*)HxMem.Alloc(8 * 65536);
        HxArena* arena = HxArena.Create();
        int n = global::FiltersBench.Main.run(arena, buf);
        for (int i = 0; i < n; i++) Console.WriteLine(buf[i].ToString("R", CultureInfo.InvariantCulture));
        HxArena.Destroy(arena);
        return 0;
    }
}
