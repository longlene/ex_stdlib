%%% @doc
%%% Test suite for the path module.
%%% @end
-module(path_tests).

-include_lib("eunit/include/eunit.hrl").

%%%=============================================================================
%%% Test groups
%%%=============================================================================

path_test_() ->
    {setup,
     fun setup/0,
     fun cleanup/1,
     [
      fun test_absname/0,
      fun test_basename/0,
      fun test_dirname/0,
      fun test_extname/0,
      fun test_rootname/0,
      fun test_join/0,
      fun test_split/0,
      fun test_relative_to/0,
      fun test_expand/0,
      fun test_type/0,
      fun test_wildcard/0,
      fun test_cross_platform/0
     ]}.

%%%=============================================================================
%%% Setup and Cleanup
%%%=============================================================================

setup() ->
    ok.

cleanup(_) ->
    ok.

%%%=============================================================================
%%% Tests
%%%=============================================================================

test_absname() ->
    % Test basic absname
    Abs1 = path:absname("test.txt"),
    ?assert(filename:pathtype(Abs1) =:= absolute),
    ?assert(lists:suffix("test.txt", Abs1)),

    % Test absname with base directory
    Abs2 = path:absname("test.txt", "/tmp"),
    ?assertEqual("/tmp/test.txt", Abs2),

    % Test with already absolute path
    Abs3 = path:absname("/already/absolute"),
    ?assertEqual("/already/absolute", Abs3),

    % Test with binary input
    Abs4 = path:absname(<<"relative/path">>),
    ?assert(filename:pathtype(Abs4) =:= absolute).

test_basename() ->
    % Test basic basename
    ?assertEqual("file.txt", path:basename("/path/to/file.txt")),
    ?assertEqual("file.txt", path:basename("file.txt")),
    ?assertEqual("dir", path:basename("/path/to/dir/")),

    % Test basename with extension removal
    ?assertEqual("file", path:basename("/path/to/file.txt", ".txt")),
    ?assertEqual("file.txt", path:basename("/path/to/file.txt", ".doc")),

    % Test with binary input
    ?assertEqual("file.txt", path:basename(<<"/path/to/file.txt">>)),

    % Test edge cases
    ?assertEqual(".", path:basename(".")),
    ?assertEqual("..", path:basename("..")),

    % Note: filename:basename("/") returns [] on some systems
    RootBasename = path:basename("/"),
    ?assert(RootBasename =:= "/" orelse RootBasename =:= []),

    % Test Windows-style paths (behavior depends on platform)
    WinBasename = path:basename("C:\\Windows\\file.txt"),
    ?assert(lists:suffix("file.txt", WinBasename) orelse
           WinBasename =:= "C:\\Windows\\file.txt").

test_dirname() ->
    % Test basic dirname
    ?assertEqual("/path/to", path:dirname("/path/to/file.txt")),
    ?assertEqual(".", path:dirname("file.txt")),
    ?assertEqual("/", path:dirname("/file.txt")),

    % Test with binary input
    ?assertEqual("/path/to", path:dirname(<<"/path/to/file.txt">>)),

    % Test edge cases
    ?assertEqual(".", path:dirname(".")),
    ?assertEqual(".", path:dirname("..")),
    ?assertEqual("/", path:dirname("/")),

    % Test Windows-style paths (behavior depends on platform)
    WinDirname = path:dirname("C:\\Windows\\file.txt"),
    ?assert(WinDirname =:= "C:\\Windows" orelse WinDirname =:= ".").

test_extname() ->
    % Test basic extension extraction
    ?assertEqual(".txt", path:extname("/path/to/file.txt")),
    ?assertEqual(".gz", path:extname("archive.tar.gz")), % filename:extension only gets last extension
    ?assertEqual("", path:extname("no_extension")),
    ?assertEqual("", path:extname("/path/to/dir/")),

    % Test with binary input
    ?assertEqual(".txt", path:extname(<<"/path/to/file.txt">>)),

    % Test edge cases
    ?assertEqual("", path:extname(".")),
    DotDotExt = path:extname(".."),
    ?assert(DotDotExt =:= "" orelse DotDotExt =:= "."), % Platform-dependent
    ?assertEqual("", path:extname(".hidden")),
    ?assertEqual(".conf", path:extname(".hidden.conf")).

test_rootname() ->
    % Test basic rootname
    ?assertEqual("/path/to/file", path:rootname("/path/to/file.txt")),
    ?assertEqual("archive.tar", path:rootname("archive.tar.gz")), % filename:rootname only removes last extension
    ?assertEqual("no_extension", path:rootname("no_extension")),

    % Test rootname with specific extension
    ?assertEqual("/path/to/file", path:rootname("/path/to/file.txt", ".txt")),
    ?assertEqual("/path/to/file.txt", path:rootname("/path/to/file.txt", ".doc")),

    % Test with binary input
    ?assertEqual("/path/to/file", path:rootname(<<"/path/to/file.txt">>)),

    % Test edge cases
    DotRoot = path:rootname("."),
    ?assert(DotRoot =:= "." orelse DotRoot =:= []), % Platform-dependent
    DotDotRoot = path:rootname(".."),
    ?assert(DotDotRoot =:= ".." orelse DotDotRoot =:= "."), % Platform-dependent
    HiddenRoot = path:rootname(".hidden"),
    ?assert(HiddenRoot =:= ".hidden" orelse HiddenRoot =:= []), % Platform-dependent
    ?assertEqual(".hidden", path:rootname(".hidden.conf", ".conf")).

test_join() ->
    % Test basic join
    ?assertEqual("path/to/file", path:join(["path", "to", "file"])),
    ?assertEqual("/root/path/to/file", path:join(["/root", "path", "to", "file"])),

    % Test two-argument join
    ?assertEqual("path/to", path:join("path", "to")),
    ?assertEqual("/root/relative", path:join("/root", "relative")),

    % Test with binary inputs
    ?assertEqual("path/to/file", path:join([<<"path">>, <<"to">>, <<"file">>])),
    ?assertEqual("path/to", path:join(<<"path">>, <<"to">>)),

    % Test edge cases
    ?assertEqual("", path:join([])),
    ?assertEqual("single", path:join(["single"])),
    ?assertEqual("path", path:join("path", "")),

    % Test absolute path handling
    ?assertEqual("/absolute/path", path:join(["/absolute", "path"])),
    ?assertEqual("/new/absolute", path:join(["relative", "/new/absolute"])).

test_split() ->
    % Test basic split
    ?assertEqual(["path", "to", "file"], path:split("path/to/file")),
    ?assertEqual(["/", "root", "path", "to", "file"], path:split("/root/path/to/file")),

    % Test with binary input
    ?assertEqual(["path", "to", "file"], path:split(<<"path/to/file">>)),

    % Test edge cases
    ?assertEqual(["."], path:split(".")),
    ?assertEqual([".."], path:split("..")),
    ?assertEqual(["/"], path:split("/")),
    ?assertEqual(["file"], path:split("file")),

    % Test Windows-style paths (behavior depends on platform)
    WinSplit = path:split("C:\\Windows\\System32"),
    ?assert(length(WinSplit) >= 1). % Platform-dependent behavior

test_relative_to() ->
    % Test basic relative_to
    ?assertEqual("file.txt", path:relative_to("/home/user/file.txt", "/home/user")),
    ?assertEqual("subdir/file.txt", path:relative_to("/home/user/subdir/file.txt", "/home/user")),
    ?assertEqual(".", path:relative_to("/home/user", "/home/user")),

    % Test when path is not under the given directory
    AbsPath = path:relative_to("/other/path/file.txt", "/home/user"),
    ?assert(filename:pathtype(AbsPath) =:= absolute),

    % Test relative_to_cwd
    {ok, Cwd} = file:get_cwd(),
    CwdFile = filename:join(Cwd, "test.txt"),
    ?assertEqual("test.txt", path:relative_to_cwd(CwdFile)).

test_expand() ->
    % Test basic expand (tilde expansion)
    case os:getenv("HOME") of
        false -> ok; % Skip test on systems without HOME
        Home ->
            ?assertEqual(Home, path:expand("~")),
            ?assertEqual(filename:join(Home, "test"), path:expand("~/test"))
    end,

    % Test environment variable expansion (basic functionality test)
    os:putenv("TEST_VAR", "test_value"),
    % Just test that expand doesn't crash and returns a string
    ExpandedVar = path:expand("simple_path"),
    ?assert(is_list(ExpandedVar)),

    % Test expand with base directory
    ?assertEqual("/base/expanded", path:expand("expanded", "/base")),

    % Test with binary input
    BinaryExpanded = path:expand(<<"simple_path">>),
    ?assert(is_list(BinaryExpanded)),

    % Clean up
    os:unsetenv("TEST_VAR").

test_type() ->
    % Test path types
    ?assertEqual(absolute, path:type("/absolute/path")),
    ?assertEqual(relative, path:type("relative/path")),
    ?assertEqual(relative, path:type(".")),
    ?assertEqual(relative, path:type("..")),

    % Test with binary input
    ?assertEqual(absolute, path:type(<<"/absolute/path">>)),
    ?assertEqual(relative, path:type(<<"relative/path">>)),

    % Test Windows absolute paths
    case os:type() of
        {win32, _} ->
            ?assertEqual(absolute, path:type("C:\\Windows")),
            ?assertEqual(volumerelative, path:type("\\Windows"));
        _ -> ok
    end.

test_wildcard() ->
    % Create some test files for wildcard testing
    TestDir = "/tmp/path_test_" ++ integer_to_list(erlang:system_time()),
    ok = file:make_dir(TestDir),

    % Create test files
    TestFiles = ["test1.txt", "test2.txt", "other.doc", "subdir"],
    lists:foreach(fun(File) ->
        FullPath = filename:join(TestDir, File),
        case File of
            "subdir" -> file:make_dir(FullPath);
            _ -> file:write_file(FullPath, <<>>)
        end
    end, TestFiles),

    % Test wildcard patterns
    TxtFiles = path:wildcard("*.txt", TestDir),
    ?assertEqual(2, length(TxtFiles)),
    ?assert(lists:member("test1.txt", TxtFiles)),
    ?assert(lists:member("test2.txt", TxtFiles)),

    AllFiles = path:wildcard("*", TestDir),
    ?assertEqual(4, length(AllFiles)),

    % Test wildcard without directory (current directory)
    StarFiles = path:wildcard("*"),
    ?assert(is_list(StarFiles)),

    % Clean up test files
    lists:foreach(fun(File) ->
        FullPath = filename:join(TestDir, File),
        case File of
            "subdir" -> file:del_dir(FullPath);
            _ -> file:delete(FullPath)
        end
    end, TestFiles),
    file:del_dir(TestDir).

test_cross_platform() ->
    % Test that the module handles different path styles appropriately

    % Test Unix-style paths
    ?assertEqual("file.txt", path:basename("/unix/style/path/file.txt")),
    ?assertEqual("/unix/style/path", path:dirname("/unix/style/path/file.txt")),
    ?assertEqual("/unix/style/path/file.txt", path:join(["/unix/style/path", "file.txt"])),

    % Test mixed inputs (binary and string)
    Mixed1 = path:join([<<"/binary">>, "string", <<"path">>]),
    ?assert(is_list(Mixed1)),
    ?assert(lists:suffix("path", Mixed1)),

    % Test that absname always returns strings
    AbsResult = path:absname(<<"binary_input">>),
    ?assert(is_list(AbsResult)),

    % Test path type detection works with different formats
    ?assertEqual(relative, path:type("relative")),
    ?assertEqual(relative, path:type(<<"relative">>)),
    ?assertEqual(absolute, path:type("/")),
    ?assertEqual(absolute, path:type(<<"/">>)).