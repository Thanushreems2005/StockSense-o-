# rebuild.ps1
# Rebuilds the StockSense O database from scratch.
# Run from the project root: .\rebuild.ps1
# Optional: .\rebuild.ps1 -ShowOutput
# The script asks you to confirm the database name and type the password.
# It drops and recreates the database, runs sql\001_*.sql to 008_*.sql,
# then runs every SQL test in sql\tests\. It stops at the first failure.

# Use advanced function parameter handling.
[CmdletBinding()]
param(
    # Database name to drop and recreate.
    [ValidatePattern('^[a-z_][a-z0-9_]*$')]
    [string]$DbName = 'stock_sense_o',

    # PostgreSQL user name.
    [string]$DbUser = 'postgres',

    # PostgreSQL server host. Do not use the name $Host.
    [string]$DbHost = 'localhost',

    # PostgreSQL server port.
    [int]$Port = 5432,

    # Full path to psql.exe.
    [string]$Psql = 'C:\Program Files\PostgreSQL\17\bin\psql.exe',

    # Switch to print full psql output for every file.
    [switch]$ShowOutput
)

# Save the project root from the script location.
$ProjectRoot = $PSScriptRoot

# Build the SQL folder path.
$SqlDir = Join-Path $ProjectRoot 'sql'

# Build the SQL tests folder path.
$TestsDir = Join-Path $ProjectRoot 'sql\tests'

# Stop if psql.exe is missing.
if (-not (Test-Path -LiteralPath $Psql)) {
    Write-Host "ERROR: psql.exe not found at $Psql"
    exit 1
}

# Run one psql command and return its exit code and output lines.
function Invoke-Psql {
    param(
        # Database to connect to.
        [string]$Database,

        # Arguments passed to psql after the connection options.
        [string[]]$PsqlArgs
    )

    # Run psql with ON_ERROR_STOP and merge stderr into stdout.
    $output = & $Psql -X -v ON_ERROR_STOP=1 -h $DbHost -p $Port -U $DbUser -d $Database @PsqlArgs 2>&1 | ForEach-Object { "$_" }

    # Save the native command exit code before doing anything else.
    $exitCode = $LASTEXITCODE

    # Return both the exit code and the output lines.
    return [pscustomobject]@{
        ExitCode = $exitCode
        Output = @($output)
    }
}

# Run the rebuild and return 0 on success or 1 on failure.
function Invoke-Rebuild {
    # Recreate the database by connecting to the maintenance database.
    $createResult = Invoke-Psql -Database 'postgres' -PsqlArgs @('-c', "DROP DATABASE IF EXISTS $DbName WITH (FORCE);", '-c', "CREATE DATABASE $DbName;")

    # Show full output when requested.
    if ($ShowOutput) {
        $createResult.Output | ForEach-Object { Write-Host $_ }
    }

    # Stop if the database could not be recreated.
    if ($createResult.ExitCode -ne 0) {
        if (-not $ShowOutput) {
            $createResult.Output | ForEach-Object { Write-Host $_ }
        }
        Write-Host 'FAILED: recreate database'
        return 1
    }

    # Tell the user that the database was recreated.
    Write-Host 'ok database recreated'

    # Find numbered SQL files in sql and sort them by name.
    $sqlFiles = Get-ChildItem -LiteralPath $SqlDir -Filter '*.sql' -File | Where-Object { $_.Name -match '^\d{3}_' } | Sort-Object Name

    # Run each schema SQL file in order.
    foreach ($file in $sqlFiles) {
        # Run this SQL file against the new database.
        $result = Invoke-Psql -Database $DbName -PsqlArgs @('-f', $file.FullName)

        # Show full output when requested.
        if ($ShowOutput) {
            $result.Output | ForEach-Object { Write-Host $_ }
        }

        # Stop at the first failing SQL file.
        if ($result.ExitCode -ne 0) {
            if (-not $ShowOutput) {
                $result.Output | ForEach-Object { Write-Host $_ }
            }
            Write-Host "FAILED: $($file.Name)"
            return 1
        }

        # Report a successful SQL file.
        Write-Host "ok $($file.Name)"
    }

    # Start the total count of PASS lines.
    $totalPass = 0

    # Find SQL test files and sort them by name.
    $testFiles = Get-ChildItem -LiteralPath $TestsDir -Filter '*.sql' -File | Sort-Object Name

    # Run each SQL test file in order.
    foreach ($file in $testFiles) {
        # Run this test file against the rebuilt database.
        $result = Invoke-Psql -Database $DbName -PsqlArgs @('-f', $file.FullName)

        # Show full output when requested.
        if ($ShowOutput) {
            $result.Output | ForEach-Object { Write-Host $_ }
        }

        # Count PASS lines in this test output.
        $passCount = @($result.Output | Where-Object { $_ -cmatch '\bPASS\b' }).Count

        # Find failure lines that older tests print without raising an error.
        $failLines = @($result.Output | Where-Object { $_ -cmatch '\bFAIL\b' -or $_ -cmatch 'ERROR:' })

        # Fail if psql failed or any failure line was found.
        if ($result.ExitCode -ne 0 -or $failLines.Count -gt 0) {
            if (-not $ShowOutput) {
                if ($failLines.Count -gt 0) {
                    $failLines | ForEach-Object { Write-Host $_ }
                } else {
                    $result.Output | ForEach-Object { Write-Host $_ }
                }
            }
            Write-Host "FAILED: $($file.Name)"
            return 1
        }

        # Add this file's PASS lines to the total.
        $totalPass += $passCount

        # Report a successful test file with its PASS count.
        Write-Host "ok $($file.Name) ($passCount PASS)"
    }

    # Report the final test summary.
    Write-Host "All SQL tests passed: $totalPass PASS lines, 0 FAIL."

    # Return success.
    return 0
}

# Print a warning before making any changes.
Write-Host "WARNING: This will DROP and recreate database '$DbName'."

# Ask the user to confirm the database name.
$confirmation = Read-Host 'Type the database name to confirm'

# Stop if the typed name does not match.
if ($confirmation -cne $DbName) {
    Write-Host 'Database name did not match. No changes were made.'
    exit 1
}

# Track whether this script created the PGPASSWORD value.
$scriptSetPassword = $false

# Ask for a password only when PGPASSWORD is not already set.
if ([string]::IsNullOrEmpty($env:PGPASSWORD)) {
    # Read the password without showing it on screen.
    $securePassword = Read-Host -AsSecureString "Enter password for PostgreSQL user $DbUser"

    # Convert the secure string to plain text for the psql environment variable.
    $credential = New-Object -TypeName System.Net.NetworkCredential -ArgumentList '', $securePassword

    # Set PGPASSWORD for this PowerShell session only.
    $env:PGPASSWORD = $credential.Password

    # Remember that this script must remove the variable in the finally block.
    $scriptSetPassword = $true
}

# Set the client encoding for all psql calls.
$env:PGCLIENTENCODING = 'UTF8'

# Start with a failure exit code in case the script stops unexpectedly.
$exitCode = 1

# Always remove a password that this script set.
try {
    # Run the rebuild and keep its exit code.
    $exitCode = Invoke-Rebuild
}
finally {
    # Remove PGPASSWORD only if this script set it.
    if ($scriptSetPassword) {
        Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
    }
}

# Exit with the rebuild result.
exit $exitCode
