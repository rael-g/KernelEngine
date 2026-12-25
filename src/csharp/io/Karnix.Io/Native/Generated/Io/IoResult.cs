using System.Numerics;

using Karnix.Completion.Native;
using Karnix.FileSystem.Native;
using Karnix.Result.Native;

namespace Karnix.Io.Native;

public unsafe partial struct IoResult
{
    [NativeTypeName("ke_file_handle")]
    public Karnix.FileSystem.Native.ke_file_handle File;

    public void* Bytes;

    [NativeTypeName("uint64_t")]
    public ulong Size;

    [NativeTypeName("ke_file_stat")]
    public Karnix.FileSystem.Native.FileStat Stat;

    public bool Exists;

    [NativeTypeName("ke_io_dir_entry *")]
    public IoDirEntry* Entries;

    [NativeTypeName("uint32_t")]
    public uint EntryCount;
}
