# Pin the PSScriptAnalyzer ruleset of this repository (issue #50, the
# PoshCode PowerShell Practice and Style guide as its reference:
# https://poshcode.gitbook.io/powershell-practice-and-style).
#
# The Analyze task of build.ps1 passes this file to Invoke-ScriptAnalyzer
# and fails the build on every Error and Warning finding, so a rule that
# fires at Information severity (PSProvideCommentHelp,
# PSUseOutputTypeCorrectly) is advisory: visible in an editor that loads
# this file, never build-breaking.
#
# IncludeRules is the complete rule set the gate runs - nothing else, so a
# future PSScriptAnalyzer release cannot change what CI enforces: new rules
# are adopted here deliberately. The style rules below are off in
# PSScriptAnalyzer's default settings (measured: a probe script full of
# misindentation, lowercase command names and one-line blocks raises only
# alias and Write-Host findings without a settings file), which is why the
# analyzer used to pass this repository without ever checking style.

@{
    IncludeRules = @(
        # Correctness and security - the default settings run these already.
        'PSAvoidAssignmentToAutomaticVariable',
        'PSAvoidDefaultValueForMandatoryParameter',
        'PSAvoidDefaultValueSwitchParameter',
        'PSAvoidExclaimOperator',
        'PSAvoidGlobalAliases',
        'PSAvoidGlobalFunctions',
        'PSAvoidGlobalVars',
        'PSAvoidInvokingEmptyMembers',
        'PSAvoidMultipleTypeAttributes',
        'PSAvoidNullOrEmptyHelpMessageAttribute',
        'PSAvoidOverwritingBuiltInCmdlets',
        'PSAvoidReservedWordsAsFunctionNames',
        'PSAvoidSemicolonsAsLineTerminators',
        'PSAvoidShouldContinueWithoutForce',
        'PSAvoidTrailingWhitespace',
        'PSAvoidUsingAllowUnencryptedAuthentication',
        'PSAvoidUsingBrokenHashAlgorithms',
        'PSAvoidUsingCmdletAliases',
        'PSAvoidUsingComputerNameHardcoded',
        'PSAvoidUsingConvertToSecureStringWithPlainText',
        'PSAvoidUsingDeprecatedManifestFields',
        'PSAvoidUsingEmptyCatchBlock',
        'PSAvoidUsingInvokeExpression',
        'PSAvoidUsingPlainTextForPassword',
        'PSAvoidUsingPositionalParameters',
        'PSAvoidUsingUsernameAndPasswordParams',
        'PSAvoidUsingWMICmdlet',
        'PSAvoidUsingWriteHost',
        'PSMisleadingBacktick',
        'PSMissingModuleManifestField',
        'PSPossibleIncorrectComparisonWithNull',
        'PSPossibleIncorrectUsageOfAssignmentOperator',
        'PSPossibleIncorrectUsageOfRedirectionOperator',
        'PSProvideCommentHelp',
        'PSReservedCmdletChar',
        'PSReservedParams',
        'PSReviewUnusedParameter',
        'PSShouldProcess',
        'PSUseApprovedVerbs',
        'PSUseBOMForUnicodeEncodedFile',
        'PSUseCmdletCorrectly',
        'PSUseConsistentParameterSetName',
        'PSUseConsistentParametersKind',
        'PSUseConstrainedLanguageMode',
        'PSUseDeclaredVarsMoreThanAssignments',
        'PSUseLiteralInitializerForHashtable',
        'PSUseOutputTypeCorrectly',
        'PSUseProcessBlockForPipelineCommand',
        'PSUsePSCredentialType',
        'PSUseShouldProcessForStateChangingFunctions',
        'PSUseSingleValueFromPipelineParameter',
        'PSUseSingularNouns',
        'PSUseSupportsShouldProcess',
        'PSUseToExportFieldsInManifest',
        'PSUseUTF8EncodingForHelpFile',
        'PSUseUsingScopeModifierInNewRunspaces',

        # Style: PSScriptAnalyzer's default settings leave these off. The
        # repository already follows the shapes configured below (the style
        # rules came out clean on every module except the fixes of the
        # commit that introduced this file).
        'PSAlignAssignmentStatement',
        'PSPlaceCloseBrace',
        'PSPlaceOpenBrace',
        'PSUseConsistentIndentation',
        'PSUseConsistentWhitespace'
    )

    Rules = @{
        # One True Brace Style (PoshCode Code Layout and Formatting): the
        # opening brace ends the line, the closing brace starts one.
        PSPlaceOpenBrace = @{
            Enable             = $true
            OnSameLine         = $true
            NewLineAfter       = $true
            IgnoreOneLineBlock = $true
        }

        PSPlaceCloseBrace = @{
            Enable             = $true
            NewLineAfter       = $true
            IgnoreOneLineBlock = $true
            NoEmptyLineBefore  = $false
        }

        # Four spaces per level (PoshCode Code Layout and Formatting).
        # PipelineIndentation 'None' is a measured decision, not a default:
        # with 'IncreaseIndentationForFirstPipeline' the rule wants
        # Pester's '{ ... } | Should ...' idiom and every multi-line
        # pipeline re-indented, which raised 274 findings on code that
        # follows this repository's own continuation style - 'None'
        # accepts that style (148 findings in one test file dropped to 0
        # without changing a byte) and keeps the brace-level checks.
        PSUseConsistentIndentation = @{
            Enable              = $true
            Kind                = 'space'
            IndentationSize     = 4
            PipelineIndentation = 'None'
        }

        # PoshCode: single space around operators and separators, none
        # inside parentheses. CheckParameter stays off and hashtable
        # assignment operators are ignored, as PSScriptAnalyzer's own
        # CodeFormatting preset has it.
        PSUseConsistentWhitespace = @{
            Enable                                  = $true
            CheckInnerBrace                         = $true
            CheckOpenBrace                          = $true
            CheckOpenParen                          = $true
            CheckOperator                           = $true
            CheckPipe                               = $true
            CheckPipeForRedundantWhitespace         = $false
            CheckSeparator                          = $true
            CheckParameter                          = $false
            IgnoreAssignmentOperatorInsideHashTable = $true
        }

        # Alignment of '=' in consecutive assignment statements. Hashtable
        # alignment is off on purpose: the module manifests (.psd1) are
        # data files whose layout the Plaster template and the release
        # flow own, and aligning their keys would churn files that a
        # release step rewrites anyway (measured: 17 findings on one
        # manifest with it on).
        PSAlignAssignmentStatement = @{
            Enable         = $true
            CheckHashtable = $false
        }
    }
}

# Deliberately NOT included, with the reason each time:
#
# PSUseCorrectCasing - the rule looks up the real name of every command
# reference through PSScriptAnalyzer's nested 'Get-Command' runspace pool,
# which races when rules run in parallel (PowerShell/PSScriptAnalyzer#2229;
# measured here: 2 of 10 runs crashed with it enabled, 0 of 12 without it,
# 0 of 10 with the default settings that do not run the rule). Enable it
# again when a PSScriptAnalyzer release carries the fix of PR #2206.
#
# PSAvoidLongLines, PSAvoidUsingDoubleQuotesForConstantString - off by
# default in PSScriptAnalyzer and both fight a style this repository uses
# on purpose: long message strings are not wrapped, and constants are
# double-quoted so that every string that interpolates looks the same.
#
# PSUseCompatibleCmdlets, PSUseCompatibleCommands, PSUseCompatibleSyntax,
# PSUseCompatibleTypes - require compatibility profiles to say anything;
# the repository tests the real editions instead (build.ps1 runs the whole
# suite on Windows PowerShell 5.1 in child processes and on PowerShell 7).
#
# The PSDSC* rules - this repository ships no DSC resources.
