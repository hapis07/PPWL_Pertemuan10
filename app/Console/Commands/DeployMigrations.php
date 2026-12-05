<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use RuntimeException;

class DeployMigrations extends Command
{
    protected $signature = 'app:migrate';

    protected $description = 'Run database migrations with a shared database lock';

    public function handle(): int
    {
        $connectionName = DB::getDefaultConnection();
        $driver = config("database.connections.{$connectionName}.driver");
        $lockName = 'ppwl_pertemuan10_migrations';

        if ($driver === 'pgsql') {
            if (! config('database.connections.pgsql_migration_lock.url')) {
                throw new RuntimeException('DATABASE_URL_UNPOOLED is required to safely lock PostgreSQL migrations.');
            }

            $lockConnection = DB::connection('pgsql_migration_lock');
            $lockConnection->select('SELECT pg_advisory_lock(hashtext(?))', [$lockName]);
        } elseif ($driver === 'mysql') {
            $lockConnection = DB::connection($connectionName);
            $lock = $lockConnection->selectOne('SELECT GET_LOCK(?, 120) AS acquired', [$lockName]);

            if ((int) $lock->acquired !== 1) {
                throw new RuntimeException('Could not acquire the database migration lock within 120 seconds.');
            }
        } else {
            throw new RuntimeException("Database migration locking is not supported for driver [{$driver}].");
        }

        try {
            return $this->call('migrate', ['--force' => true]);
        } finally {
            if ($driver === 'pgsql') {
                $lockConnection->select('SELECT pg_advisory_unlock(hashtext(?))', [$lockName]);
            } else {
                $lockConnection->selectOne('SELECT RELEASE_LOCK(?) AS released', [$lockName]);
            }
        }
    }
}
