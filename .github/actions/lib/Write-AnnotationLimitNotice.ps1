# Says when a step writes more error annotations than GitHub shows.
#
#   GitHub shows the first 10 error annotations of a step and drops the rest
#   without a word, so the run's summary looks shorter than the failure list.
#
#   Saying so sends the reader to the log, where every failure is.
#
#   AnnotationCount is how many error annotations the step wrote.
#
function Write-AnnotationLimitNotice {

    param(
        [int] $AnnotationCount
    )

    # GitHub's documented limit for error annotations in one step.
    $errorAnnotationsShownPerStep = 10

    $hiddenCount = $AnnotationCount - $errorAnnotationsShownPerStep
    if ($hiddenCount -le 0) {
        return
    }

    Write-Host (
        "GitHub shows the first $errorAnnotationsShownPerStep error annotations of a step: " +
        "the other $hiddenCount are in this log alone.") `
        -ForegroundColor Yellow
}
