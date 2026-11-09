@{
    # PSScriptAnalyzer для AppArbiter.
    # Код пишется на Linux (pwsh 7), но обязан работать на Windows PowerShell 5.1 —
    # поэтому включены правила совместимости с профилем 5.1, а стилевые правила
    # (Write-Host в установщиках, ShouldProcess у UI-функций) намеренно не включены.
    Severity     = @('Error', 'Warning')
    IncludeRules = @(
        'PSUseCompatibleSyntax'
        'PSUseCompatibleCommands'
        'PSAvoidUsingEmptyCatchBlock'
        'PSPossibleIncorrectComparisonWithNull'
        'PSAvoidUsingInvokeExpression'
    )
    Rules        = @{
        PSUseCompatibleSyntax   = @{
            Enable         = $true
            TargetVersions = @('5.1')
        }
        PSUseCompatibleCommands = @{
            Enable         = $true
            TargetProfiles = @('win-8_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework')
        }
    }
}
