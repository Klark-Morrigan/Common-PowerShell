# Splits a comma-separated list of absolute paths into FileInfo objects,
# dropping any empty entries produced by consecutive commas.
#
function ConvertTo-TestFileInfos {

    param(
        [string] $CsvPaths
    )

    $items = @(
        $CsvPaths -split ',' |
            Where-Object { $_ } |
            ForEach-Object { [System.IO.FileInfo] $_ }
    )

    # The unary comma stops PowerShell unrolling a single-element or empty array
    # when the caller assigns the return value without wrapping it in @().
    , $items
}
