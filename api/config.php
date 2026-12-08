<?php
declare(strict_types=1);

$tokenSecret = getenv('SAKAYKO_TOKEN_SECRET');
if ($tokenSecret === false || $tokenSecret === '') {
    $secretFile = __DIR__ . '/.sakayko_token_secret.php';
    $lockFile = __DIR__ . '/.sakayko_token_secret.lock';
    $lock = @fopen($lockFile, 'c');

    if ($lock === false || !flock($lock, LOCK_EX)) {
        error_log('SakayKo could not lock the local token secret file.');
        $tokenSecret = '';
    } else {
        try {
            if (!is_file($secretFile)) {
                try {
                    $generated = bin2hex(random_bytes(32));
                } catch (Throwable $error) {
                    error_log('SakayKo could not generate a local token secret: ' . $error->getMessage());
                    $generated = '';
                }

                if ($generated !== '') {
                    $source = "<?php\nreturn " . var_export($generated, true) . ";\n";
                    if (file_put_contents($secretFile, $source, LOCK_EX) === false) {
                        error_log('SakayKo could not save the local token secret.');
                    }
                }
            }

            if (is_file($secretFile)) {
                $storedSecret = require $secretFile;
                $tokenSecret = is_string($storedSecret) ? $storedSecret : '';
            } else {
                $tokenSecret = '';
            }
        } finally {
            flock($lock, LOCK_UN);
            fclose($lock);
        }
    }
}

return [
    'db_host' => getenv('SAKAYKO_DB_HOST') ?: '127.0.0.1',
    'db_name' => getenv('SAKAYKO_DB_NAME') ?: 'sakayko_db',
    'db_user' => getenv('SAKAYKO_DB_USER') ?: 'root',
    'db_password' => getenv('SAKAYKO_DB_PASSWORD') ?: '',
    'token_secret' => $tokenSecret,
    'cors_origin' => getenv('SAKAYKO_CORS_ORIGIN') ?: '*',
];
