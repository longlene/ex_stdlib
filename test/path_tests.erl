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
      fun test_relative/0,
      fun test_safe_relative/0,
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
    ?assertEqual(<<"file.txt">>, path:basename(<<"/path/to/file.txt">>)),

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
    ?assertEqual(<<"/path/to">>, path:dirname(<<"/path/to/file.txt">>)),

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
    ?assertEqual(<<".txt">>, path:extname(<<"/path/to/file.txt">>)),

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
    ?assertEqual(<<"/path/to/file">>, path:rootname(<<"/path/to/file.txt">>)),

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
    ?assertEqual(<<"path/to/file">>, path:join([<<"path">>, <<"to">>, <<"file">>])),
    ?assertEqual(<<"path/to">>, path:join(<<"path">>, <<"to">>)),

    % Test edge cases
    ?assertEqual("", path:join([])),
    ?assertEqual("single", path:join(["single"])),
    ?assertEqual("path", path:join("path", "")),

    % Test absolute path handling
    ?assertEqual("/absolute/path", path:join(["/absolute", "path"])),
    ?assertEqual("relative/new/absolute", path:join(["relative", "/new/absolute"])),
    ?assertEqual("foo", path:join("foo/", "")),
    ?assertEqual("bar", path:join("", "bar")),
    ?assertEqual("/bar", path:join("/", "bar")).

test_split() ->
    % Test basic split
    ?assertEqual(["path", "to", "file"], path:split("path/to/file")),
    ?assertEqual(["/", "root", "path", "to", "file"], path:split("/root/path/to/file")),

    % Test with binary input
    ?assertEqual([<<"path">>, <<"to">>, <<"file">>], path:split(<<"path/to/file">>)),

    % Test edge cases
    ?assertEqual(["."], path:split(".")),
    ?assertEqual([".."], path:split("..")),
    ?assertEqual(["/"], path:split("/")),
    ?assertEqual(["file"], path:split("file")),

    % Test Windows-style paths (behavior depends on platform)
    WinSplit = path:split("C:\\Windows\\System32"),
    ?assert(length(WinSplit) >= 1). % Platform-dependent behavior

test_relative_to() ->
    ?assertEqual("file.txt", path:relative_to("/home/user/file.txt", "/home/user")),
    ?assertEqual("subdir/file.txt", path:relative_to("/home/user/subdir/file.txt", "/home/user")),
    ?assertEqual(".", path:relative_to("/home/user", "/home/user")),
    ?assertEqual(<<"foo">>, path:relative_to(<<"/usr/local/foo">>, <<"/usr/local">>)),
    ?assertEqual("usr/local/foo", path:relative_to("/usr/local/foo", "/")),
    ?assertEqual("/usr/local/foo", path:relative_to("/usr/local/foo", "/etc")),
    ?assertEqual(".", path:relative_to("/usr/local/../foo", "/usr/foo")),
    ?assertEqual("bar", path:relative_to("/usr/local/../foo/bar", "/usr/foo")),
    %% force
    ?assertEqual("..", path:relative_to("/usr", "/usr/local", [force])),
    ?assertEqual("../foo", path:relative_to("/usr/foo", "/usr/local", [{force, true}])),
    ?assertEqual("../../foo/bar", path:relative_to("/usr/../foo/bar", "/etc/foo", [force])),
    %% relative paths
    ?assertEqual("foo/bar", path:relative_to("tmp/foo/bar", "tmp")),
    ?assertEqual("../foo/bar", path:relative_to("tmp/foo/bar", "tmp/bat")),
    ?assertEqual("/usr/foo/bar", path:relative_to("/usr/foo/bar", "tmp/bat")),
    ?assertEqual("bar", path:relative_to("foo/../bar", "/usr/local")),
    ?assertEqual(".", path:relative_to("foo/..", "/usr/local")),
    ?assertEqual("../foo", path:relative_to("../foo", "/usr/local")),

    {ok, Cwd} = file:get_cwd(),
    ?assertEqual("test.txt", path:relative_to_cwd(filename:join(Cwd, "test.txt"))),
    ?assertEqual(<<"test.txt">>, path:relative_to_cwd(list_to_binary(filename:join(Cwd, "test.txt")))),
    ?assertEqual("..", path:relative_to_cwd(filename:dirname(Cwd), [force])).

test_relative() ->
    ?assertEqual("usr/local/bin", path:relative("/usr/local/bin")),
    ?assertEqual(<<"usr/local/bin">>, path:relative(<<"/usr/local/bin">>)),
    ?assertEqual("usr/local/bin", path:relative("usr/local/bin")),
    ?assertEqual(".", path:relative("/")).

test_safe_relative() ->
    ?assertEqual({ok, "foo"}, path:safe_relative("foo")),
    ?assertEqual({ok, <<"deps/my_dep/app.beam">>},
                 path:safe_relative(<<"deps/my_dep/./build/../app.beam">>, "/tmp")),
    ?assertEqual(error, path:safe_relative("my_dep/../..")),
    ?assertEqual(error, path:safe_relative("/usr/local", "/tmp")),
    ?assertEqual({ok, "foo/bar"}, path:safe_join("foo", "bar")),
    ?assertEqual({ok, <<"foo/c">>}, path:safe_join(<<"foo">>, <<"b/../c">>)),
    ?assertEqual(error, path:safe_join("foo", "../bar")),
    ?assertEqual(error, path:safe_join("foo", "/bar")).

test_expand() ->
    {ok, Cwd} = file:get_cwd(),
    {ok, [[Home]]} = init:get_argument(home),
    ?assertEqual(Home, path:expand("~")),
    ?assertEqual(filename:join(Home, "test"), path:expand("~/test")),
    ?assertEqual(filename:join(Home, "b"), path:expand("~/a/../b")),
    ?assertEqual("~foo", filename:basename(path:expand("~foo"))),

    %% No environment variable expansion
    ?assertEqual(filename:join(Cwd, "$HOME"), path:expand("$HOME")),

    ?assertEqual("/foo/baz", path:expand("/foo/bar/../baz")),
    ?assertEqual(<<"/foo/baz">>, path:expand(<<"/foo/bar/../baz">>)),
    ?assertEqual("/", path:expand("/../..")),
    ?assertEqual("/foo", path:expand("/foo/./")),
    ?assertEqual(filename:join(Cwd, "foo/baz"), path:expand("foo/bar/../baz")),
    ?assertEqual(Cwd, path:expand(".")),

    ?assertEqual("/base/expanded", path:expand("expanded", "/base")),
    ?assertEqual("/baz/foo/bar", path:expand("foo/bar/../bar", "/baz")),
    ?assertEqual("/foo/bar", path:expand("/foo/bar/../bar", "/baz")),
    ?assertEqual(filename:join(Cwd, "baz/foo/bar"), path:expand("foo/bar/../bar", "baz")).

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
    ?assertEqual(<<"/binary/string/path">>, path:join([<<"/binary">>, "string", <<"path">>])),
    ?assertEqual("string/binary", path:join(["string", <<"binary">>])),

    % Results have the same type as the input path
    ?assert(is_binary(path:absname(<<"binary_input">>))),
    ?assert(is_list(path:absname("string_input"))),
    ?assertEqual(<<"/tmp/"/utf8, 16#4F60/utf8, ".txt"/utf8>>,
                 path:absname(<<16#4F60/utf8, ".txt"/utf8>>, <<"/tmp">>)),

    % Test path type detection works with different formats
    ?assertEqual(relative, path:type("relative")),
    ?assertEqual(relative, path:type(<<"relative">>)),
    ?assertEqual(absolute, path:type("/")),
    ?assertEqual(absolute, path:type(<<"/">>)).