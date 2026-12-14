# Writes one GitHub Actions error annotation per failure of a Pester run,
# so each failure shows on the run's summary and on its line of the pull request's diff,
# without opening the log.
#
#   Failures takes the list Get-PesterFailures returns.
#
#   Depends on Format-GitHubErrorAnnotation and Write-AnnotationLimitNotice
#   being dot-sourced into the same scope.
#
function Write-PesterFailureAnnotations {

    param(
        [object[]] $Failures = @()
    )

    if ($Failures.Count -eq 0) {
        return
    }

    $messageLineBreak = "`n"

    foreach ($failure in $Failures) {

        # The name leads:
        # the summary shows the first line of a message beside its title.
        $message = (@($failure.Name) + @($failure.Messages)) `
            -join $messageLineBreak

        Write-Host (
            Format-GitHubErrorAnnotation `
                -Message $message `
                -File $failure.File `
                -Line $failure.Line `
                -Title "Failed $($failure.Kind)"
        )
    }

    Write-AnnotationLimitNotice -AnnotationCount $Failures.Count
}
