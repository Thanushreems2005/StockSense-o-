# rebuild.ps1
# Rebuilds the StockSense O database from scratch.
# Run from the project root: .\rebuild.ps1
# Add -SchemaOnly -Schema s02 to build one more scenario schema without dropping the database.
# Add -CheckIsolation to prove that dropping a scenario schema does not remove shared objects.
# The script asks for database name confirmation in full rebuild mode and asks for a password when needed.
# A full rebuild drops and recreates the database, runs sql\bootstrap.sql, creates one
# scenario schema, runs sql\001_*.sql to 008_*.sql in it, then runs every SQL test in sql\tests\.
# It stops at the first failure.

# Use advanced function parameter handling.
[CmdletBinding()]
param(
    # Database name to drop and recreate, or to add a schema to with -SchemaOnly.
    [ValidatePattern('^[a-z_][a-z0-9_]*$')]
    [string]$DbName = 'stock_sense_o',

    # PostgreSQL user name.
    [string]$DbUser = 'postgres',

    # PostgreSQL server host. Do not name the host variable Host.
    [string]$DbHost = 'localhost',

    # PostgreSQL server port.
    [int]$Port = 5432,

    # Full path to psql.exe.
    [string]$Psql = 'C:\Program Files\PostgreSQL\17\bin\psql.exe',

    # Scenario schema name. The default creates s01.
    [ValidatePattern('^[a-z][a-z0-9_]*$')]
    [string]$Schema = 's01',

    # Build only one additional schema; do not drop or recreate the database.
    [switch]$SchemaOnly,

    # After the main schema passes, prove schema isolation with throwaway schemas.
    [switch]$CheckIsolation,

    # Switch to print full psql output for every file.
    [switch]$ShowOutput
)

# Save the project root from the script location.
$ProjectRoot = $PSScriptRoot

# Build the SQL folder path.
$SqlDir = Join-Path $ProjectRoot 'sql'

# Build the SQL tests folder path.
$TestsDir = Join-Path $ProjectRoot 'sql\tests'

# Build the one-time bootstrap file path.
$BootstrapFile = Join-Path $SqlDir 'bootstrap.sql'

# Refuse schema names reserved by PostgreSQL or by this project.
if ($Schema -eq 'public' -or $Schema -eq 'results' -or $Schema.StartsWith('pg_')) {
    # Print a clear error naming the reserved schema.
    Write-Host "ERROR: Schema name '$Schema' is reserved. Choose another name."
    # Exit with failure before changing anything.
    exit 1
}

# Stop if psql.exe is missing.
if (-not (Test-Path -LiteralPath $Psql)) {
    # Print the missing psql path.
    Write-Host "ERROR: psql.exe not found at $Psql"
    # Exit with failure.
    exit 1
}

# Stop if the one-time bootstrap file is missing.
if (-not (Test-Path -LiteralPath $BootstrapFile)) {
    # Print the missing bootstrap file path.
    Write-Host "ERROR: bootstrap file not found at $BootstrapFile"
    # Exit with failure.
    exit 1
}

# Run one psql command and return its exit code and output lines.
function Invoke-Psql {
    param(
        # Database to connect to.
        [string]$Database,

        # Arguments passed to psql after the connection options.
        [string[]]$PsqlArgs,

        # Optional scenario schema. Set PGOPTIONS only while this call runs.
        [string]$SearchPath
    )

    # Save the current PGOPTIONS value so it can be restored after this call.
    $previousPgOptions = [System.Environment]::GetEnvironmentVariable('PGOPTIONS', 'Process')

    # Set or clear PGOPTIONS for this call and always restore the previous value.
    try {
        # Set the scenario search path only when the caller provides one.
        if ($SearchPath) {
            # Put the scenario schema on the search path for table and test calls.
            $env:PGOPTIONS = "-c search_path=$SearchPath"
        }
        else {
            # Maintenance and bootstrap calls must not inherit a scenario search path.
            Remove-Item Env:\PGOPTIONS -ErrorAction SilentlyContinue
        }

        # Run psql with ON_ERROR_STOP and merge stderr into stdout.
        $output = & $Psql -X -v ON_ERROR_STOP=1 -h $DbHost -p $Port -U $DbUser -d $Database @PsqlArgs 2>&1 | ForEach-Object { "$_" }

        # Save the native command exit code before doing anything else.
        $exitCode = $LASTEXITCODE

        # Return both the exit code and the output lines.
        return [pscustomobject]@{
            # Native process exit code.
            ExitCode = $exitCode
            # Captured output lines.
            Output = @($output)
        }
    }
    finally {
        # Restore the saved PGOPTIONS value, or remove it if it was not set.
        if ($null -eq $previousPgOptions) {
            # Remove PGOPTIONS when it did not exist before this call.
            Remove-Item Env:\PGOPTIONS -ErrorAction SilentlyContinue
        }
        else {
            # Restore the exact PGOPTIONS value from before this call.
            $env:PGOPTIONS = $previousPgOptions
        }
    }
}

# Print full psql output when -ShowOutput is requested.
function Write-PsqlOutput {
    param(
        # Result returned by Invoke-Psql.
        [object]$Result
    )

    # Print each output line only when the switch is set.
    if ($ShowOutput) {
        # Send every output line to the host.
        $Result.Output | ForEach-Object { Write-Host $_ }
    }
}

# Print failure output unless it was already shown with -ShowOutput.
function Write-PsqlFailure {
    param(
        # Result returned by Invoke-Psql.
        [object]$Result,

        # Optional failure lines to print instead of the full output.
        [string[]]$FailLines = @()
    )

    # Avoid duplicating output already printed with -ShowOutput.
    if ($ShowOutput) {
        # Nothing more to print.
        return
    }

    # Prefer specific failure lines when they were found.
    if ($FailLines.Count -gt 0) {
        # Print each offending line.
        $FailLines | ForEach-Object { Write-Host $_ }
    }
    else {
        # Print the full psql output.
        $Result.Output | ForEach-Object { Write-Host $_ }
    }
}

# Check that sql\bootstrap.sql was run in this database.
function Assert-Bootstrap {
    param(
        # Database to check.
        [string]$Database
    )

    # Check the extension and the shared results schema in one query.
    $checkSql = "SELECT (SELECT count(*) FROM pg_extension WHERE extname = 'btree_gist') AS ext_count, (SELECT count(*) FROM pg_namespace WHERE nspname = 'results') AS results_count;"

    # Run the check with -t -A and without a scenario search path.
    $result = Invoke-Psql -Database $Database -PsqlArgs @('-t', '-A', '-c', $checkSql)

    # Keep only non-empty output lines.
    $lines = @($result.Output | Where-Object { $_.Trim() -ne '' })

    # Assume bootstrap is missing until both checks pass.
    $ok = $false

    # Parse the last non-empty output line when psql succeeded.
    if ($result.ExitCode -eq 0 -and $lines.Count -ge 1) {
        # Both counts must be exactly one.
        if ($lines[$lines.Count - 1].Trim() -eq '1|1') {
            # Mark the bootstrap check as passed.
            $ok = $true
        }
    }

    # Stop with the exact required message when bootstrap is missing.
    if (-not $ok) {
        # Print the exact missing-bootstrap message.
        Write-Host 'bootstrap.sql has not been run in this database. Run .\rebuild.ps1 for a full rebuild, or psql -f sql\bootstrap.sql first.'
        # Exit with failure.
        exit 1
    }
}

# Return true when a schema already exists in the database.
function Test-SchemaExists {
    param(
        # Database to check.
        [string]$Database,

        # Schema name to look for.
        [string]$SchemaName
    )

    # Ask PostgreSQL whether the schema name exists using -t -A.
    $sql = "SELECT count(*) FROM pg_namespace WHERE nspname = '$SchemaName';"

    # Run the check without a scenario search path.
    $result = Invoke-Psql -Database $Database -PsqlArgs @('-t', '-A', '-c', $sql)

    # Stop if the existence check itself failed.
    if ($result.ExitCode -ne 0) {
        # Print the psql failure output.
        Write-PsqlFailure -Result $result
        # Report the failed check.
        Write-Host "FAILED: check schema $SchemaName"
        # Exit with failure.
        exit 1
    }

    # Keep only non-empty output lines.
    $lines = @($result.Output | Where-Object { $_.Trim() -ne '' })

    # Return true only when the count is exactly one.
    return ($lines.Count -ge 1 -and $lines[$lines.Count - 1].Trim() -eq '1')
}

# Run all SQL test files in one scenario schema and return the total PASS count.
function Invoke-Tests {
    param(
        # Scenario schema whose search path the tests must use.
        [string]$SchemaName
    )

    # Start the total count of PASS lines.
    $totalPass = 0

    # Find SQL test files and sort them by name.
    $testFiles = Get-ChildItem -LiteralPath $TestsDir -Filter '*.sql' -File | Sort-Object Name

    # Run each SQL test file in order.
    foreach ($file in $testFiles) {
        # Run this test file with the scenario schema on the search path.
        $result = Invoke-Psql -Database $DbName -PsqlArgs @('-f', $file.FullName) -SearchPath $SchemaName

        # Show full output when requested.
        Write-PsqlOutput -Result $result

        # Count PASS lines in this test output.
        $passCount = @($result.Output | Where-Object { $_ -cmatch '\bPASS\b' }).Count

        # Find failure lines that tests print without raising an error.
        $failLines = @($result.Output | Where-Object { $_ -cmatch '\bFAIL\b' -or $_ -cmatch 'ERROR:' })

        # Fail if psql failed or any offending failure line was found.
        if ($result.ExitCode -ne 0 -or $failLines.Count -gt 0) {
            # Print offending lines, or full output when no specific line was found.
            Write-PsqlFailure -Result $result -FailLines $failLines
            # Report the failed test file.
            Write-Host "FAILED: $($file.Name)"
            # Exit with failure.
            exit 1
        }

        # Add this file's PASS lines to the total.
        $totalPass += $passCount

        # Report a successful test file with its PASS count.
        Write-Host "ok $($file.Name) ($passCount PASS)"
    }

    # Return the total PASS count for this schema.
    return $totalPass
}

# Create one scenario schema, run the numbered SQL files, then run all tests.
function Build-Schema {
    param(
        # Scenario schema to create and test.
        [string]$SchemaName
    )

    # Create the scenario schema as a maintenance call without a search path.
    $createResult = Invoke-Psql -Database $DbName -PsqlArgs @('-c', "CREATE SCHEMA $SchemaName;")

    # Show full output when requested.
    Write-PsqlOutput -Result $createResult

    # Stop if the schema could not be created.
    if ($createResult.ExitCode -ne 0) {
        # Print the psql failure output.
        Write-PsqlFailure -Result $createResult
        # Report the failed schema creation.
        Write-Host "FAILED: create schema $SchemaName"
        # Exit with failure.
        exit 1
    }

    # Report that the schema was created.
    Write-Host "ok schema $SchemaName"

    # Find numbered SQL files in sql and sort them by name.
    $sqlFiles = Get-ChildItem -LiteralPath $SqlDir -Filter '*.sql' -File | Where-Object { $_.Name -match '^\d{3}_' } | Sort-Object Name

    # Run each numbered SQL file in order.
    foreach ($file in $sqlFiles) {
        # Run this SQL file with the scenario schema on the search path.
        $result = Invoke-Psql -Database $DbName -PsqlArgs @('-f', $file.FullName) -SearchPath $SchemaName

        # Show full output when requested.
        Write-PsqlOutput -Result $result

        # Stop at the first failing SQL file.
        if ($result.ExitCode -ne 0) {
            # Print the psql failure output.
            Write-PsqlFailure -Result $result
            # Report the failed SQL file.
            Write-Host "FAILED: $($file.Name)"
            # Exit with failure.
            exit 1
        }

        # Report a successful SQL file.
        Write-Host "ok $($file.Name)"
    }

    # Run all SQL tests in this scenario and get the total PASS count.
    $totalPass = Invoke-Tests -SchemaName $SchemaName

    # Return the total PASS count for this schema.
    return $totalPass
}

# Prove that dropping one scenario schema does not remove shared objects or another scenario.
function Invoke-IsolationCheck {
    # Use fixed throwaway schema names that cannot collide with normal scenarios.
    $isoA = 'iso_check_a'

    # Use the second fixed throwaway schema name.
    $isoB = 'iso_check_b'

    # Drop leftovers from an earlier failed isolation check.
    $cleanup = Invoke-Psql -Database $DbName -PsqlArgs @('-c', "DROP SCHEMA IF EXISTS $isoA CASCADE;", '-c', "DROP SCHEMA IF EXISTS $isoB CASCADE;")

    # Stop if leftover schemas could not be removed.
    if ($cleanup.ExitCode -ne 0) {
        # Print the psql failure output.
        Write-PsqlFailure -Result $cleanup
        # Report the failed cleanup step.
        Write-Host 'FAILED: isolation check: could not clear throwaway schemas'
        # Return failure to the caller.
        return 1
    }

    # Always clean up the throwaway schemas when this function leaves.
    try {
        # Build iso_check_a with the same schema and test steps as a normal scenario.
        $passA = Build-Schema -SchemaName $isoA

        # Build iso_check_b with the same schema and test steps as a normal scenario.
        $passB = Build-Schema -SchemaName $isoB

        # Drop iso_check_a to prove it cannot remove shared objects or iso_check_b.
        $dropA = Invoke-Psql -Database $DbName -PsqlArgs @('-c', "DROP SCHEMA $isoA CASCADE;")

        # Stop if iso_check_a could not be dropped.
        if ($dropA.ExitCode -ne 0) {
            # Print the psql failure output.
            Write-PsqlFailure -Result $dropA
            # Report the failed drop clearly.
            Write-Host "FAILED: isolation check: could not drop $isoA"
            # Return failure to the caller.
            return 1
        }

        # Check that btree_gist is still installed after dropping iso_check_a.
        $extSql = "SELECT count(*) FROM pg_extension WHERE extname = 'btree_gist';"

        # Run the extension check with -t -A and without a scenario search path.
        $extResult = Invoke-Psql -Database $DbName -PsqlArgs @('-t', '-A', '-c', $extSql)

        # Keep only non-empty output lines.
        $extLines = @($extResult.Output | Where-Object { $_.Trim() -ne '' })

        # Default the extension count to zero before parsing.
        $extCount = 0

        # Parse the extension count when psql succeeded.
        if ($extResult.ExitCode -eq 0 -and $extLines.Count -ge 1) {
            # Convert the last non-empty line to an integer.
            $extCount = [int]$extLines[$extLines.Count - 1].Trim()
        }

        # Stop clearly unless btree_gist is still installed exactly once.
        if ($extResult.ExitCode -ne 0 -or $extCount -ne 1) {
            # Print the psql failure output when the query failed.
            Write-PsqlFailure -Result $extResult
            # Report the missing extension clearly.
            Write-Host "FAILED: isolation check: btree_gist count is $extCount after dropping $isoA; expected 1"
            # Return failure to the caller.
            return 1
        }

        # Count base tables in iso_check_b using -t -A without a scenario search path.
        $tableSql = "SELECT count(*) FROM information_schema.tables WHERE table_schema = '$isoB' AND table_type = 'BASE TABLE';"

        # Run the table count query.
        $tableResult = Invoke-Psql -Database $DbName -PsqlArgs @('-t', '-A', '-c', $tableSql)

        # Keep only non-empty output lines.
        $tableLines = @($tableResult.Output | Where-Object { $_.Trim() -ne '' })

        # Default the table count to zero before parsing.
        $tableCount = 0

        # Parse the table count when psql succeeded.
        if ($tableResult.ExitCode -eq 0 -and $tableLines.Count -ge 1) {
            # Convert the last non-empty line to an integer.
            $tableCount = [int]$tableLines[$tableLines.Count - 1].Trim()
        }

        # Stop clearly unless iso_check_b still has exactly 8 tables.
        if ($tableResult.ExitCode -ne 0 -or $tableCount -ne 8) {
            # Print the psql failure output when the query failed.
            Write-PsqlFailure -Result $tableResult
            # Report the wrong table count clearly.
            Write-Host "FAILED: isolation check: $isoB has $tableCount tables instead of 8"
            # Return failure to the caller.
            return 1
        }

        # Re-run all tests in iso_check_b after iso_check_a was dropped.
        $rerunPass = Invoke-Tests -SchemaName $isoB

        # Stop clearly if the re-run PASS count differs from the original count.
        if ($rerunPass -ne $passB) {
            # Report the changed PASS count clearly.
            Write-Host "FAILED: isolation check: $isoB PASS count changed from $passB to $rerunPass"
            # Return failure to the caller.
            return 1
        }

        # Report success with all verified numbers.
        Write-Host "Isolation check passed: btree_gist count=$extCount; $isoB tables=$tableCount; PASS lines iso_check_a=$passA, $isoB before=$passB after=$rerunPass."

        # Return success to the caller.
        return 0
    }
    finally {
        # Finally drop iso_check_b CASCADE as required.
        $dropB = Invoke-Psql -Database $DbName -PsqlArgs @('-c', "DROP SCHEMA IF EXISTS $isoB CASCADE;")

        # Warn if iso_check_b could not be cleaned up.
        if ($dropB.ExitCode -ne 0) {
            # Print the cleanup warning.
            Write-Host "WARNING: could not drop schema $isoB"
        }

        # Also drop iso_check_a if an earlier failure left it behind.
        $dropAResidual = Invoke-Psql -Database $DbName -PsqlArgs @('-c', "DROP SCHEMA IF EXISTS $isoA CASCADE;")

        # Warn if iso_check_a could not be cleaned up.
        if ($dropAResidual.ExitCode -ne 0) {
            # Print the cleanup warning.
            Write-Host "WARNING: could not drop schema $isoA"
        }
    }
}

# Run a full rebuild: drop database, bootstrap, build one schema, run tests.
function Invoke-FullRebuild {
    # Recreate the database by connecting to the maintenance database without a search path.
    $createResult = Invoke-Psql -Database 'postgres' -PsqlArgs @('-c', "DROP DATABASE IF EXISTS $DbName WITH (FORCE);", '-c', "CREATE DATABASE $DbName;")

    # Show full output when requested.
    Write-PsqlOutput -Result $createResult

    # Stop if the database could not be recreated.
    if ($createResult.ExitCode -ne 0) {
        # Print the psql failure output.
        Write-PsqlFailure -Result $createResult
        # Report the failed recreation.
        Write-Host 'FAILED: recreate database'
        # Return failure to the caller.
        return 1
    }

    # Tell the user that the database was recreated.
    Write-Host 'ok database recreated'

    # Run the one-time bootstrap file without a scenario search path.
    $bootstrapResult = Invoke-Psql -Database $DbName -PsqlArgs @('-f', $BootstrapFile)

    # Show full output when requested.
    Write-PsqlOutput -Result $bootstrapResult

    # Stop if bootstrap.sql could not run.
    if ($bootstrapResult.ExitCode -ne 0) {
        # Print the psql failure output.
        Write-PsqlFailure -Result $bootstrapResult
        # Report the failed bootstrap.
        Write-Host 'FAILED: bootstrap.sql'
        # Return failure to the caller.
        return 1
    }

    # Report that bootstrap.sql ran.
    Write-Host 'ok bootstrap.sql'

    # Verify that bootstrap.sql installed the extension and shared schema.
    Assert-Bootstrap -Database $DbName

    # Build the main scenario schema and run its table files and tests.
    $passCount = Build-Schema -SchemaName $Schema

    # Print the exact final line for the main schema.
    Write-Host "Schema ${Schema}: All SQL tests passed: $passCount PASS lines, 0 FAIL."

    # Run the isolation check only after the main schema passed.
    if ($CheckIsolation) {
        # Run the throwaway schema isolation proof.
        return (Invoke-IsolationCheck)
    }

    # Return success to the caller.
    return 0
}

# Add one scenario schema to an existing database without dropping anything.
function Invoke-SchemaOnly {
    # Check whether the requested schema already exists before creating anything.
    if (Test-SchemaExists -Database $DbName -SchemaName $Schema) {
        # Print the exact required refusal message.
        Write-Host "Schema $Schema already exists. Choose another name or run a full rebuild."
        # Return failure to the caller.
        return 1
    }

    # Verify bootstrap before creating any scenario schema.
    Assert-Bootstrap -Database $DbName

    # Build the new scenario schema and run its table files and tests.
    $passCount = Build-Schema -SchemaName $Schema

    # Print the exact final line for the new schema.
    Write-Host "Schema ${Schema}: All SQL tests passed: $passCount PASS lines, 0 FAIL."

    # Run the isolation check only after the main schema passed.
    if ($CheckIsolation) {
        # Run the throwaway schema isolation proof.
        return (Invoke-IsolationCheck)
    }

    # Return success to the caller.
    return 0
}

# Print a warning before making any changes in full rebuild mode.
if (-not $SchemaOnly) {
    # Warn that the database will be dropped.
    Write-Host "WARNING: This will DROP and recreate database '$DbName'."

    # Ask the user to confirm the database name.
    $confirmation = Read-Host 'Type the database name to confirm'

    # Stop if the typed name does not match.
    if ($confirmation -cne $DbName) {
        # Tell the user that nothing changed.
        Write-Host 'Database name did not match. No changes were made.'
        # Exit with failure.
        exit 1
    }
}
else {
    # Tell the user that the database will not be dropped.
    Write-Host 'Schema-only mode: the database will not be dropped.'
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
    # Choose the full rebuild or schema-only path.
    if ($SchemaOnly) {
        # Add one schema without dropping the database.
        $exitCode = Invoke-SchemaOnly
    }
    else {
        # Run a full database rebuild.
        $exitCode = Invoke-FullRebuild
    }
}
finally {
    # Remove PGPASSWORD only if this script set it.
    if ($scriptSetPassword) {
        # Clear the password from this process.
        Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
    }
}

# Exit with the rebuild result.
exit $exitCode
