# Converts an absolute host path to the path the same file has inside a container,
# where the repo is mounted,
# normalising backslashes to forward slashes for Linux container paths.
#
#   Depends on Get-ContainerRunContract being dot-sourced into the same scope.
#
function Get-ContainerRelativePath {

    param(
        [string] $ResolvedRoot,
        [System.IO.FileInfo] $File
    )

    $relativePath = $File.
        FullName.
        Substring($ResolvedRoot.Length).
        TrimStart([IO.Path]::DirectorySeparatorChar)

    "$((Get-ContainerRunContract).RepoPath)/$($relativePath.Replace('\', '/'))"
}
