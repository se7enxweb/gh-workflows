<?php

declare(strict_types=1);

namespace AppBundle\Installer;

use Netgen\Bundle\SiteInstallerBundle\Installer\NetgenSiteInstaller;

/**
 * The cjw-exponential-media install type on every database the 2.5 line supports.
 *
 * MySQL and MariaDB install from the dumps of se7enxweb/cjw-exponential-media-site-data, as
 * NetgenSiteInstaller does. SQLite and PostgreSQL install from data/<platform>/schema.sql and
 * data/<platform>/data.sql, which data/convert_cjw_media_sql.py generates from those dumps.
 */
class CjwExponentialMediaInstaller extends NetgenSiteInstaller
{
    /**
     * SHA-256 of the preset addresses in the demo content of the package: the recipient, copy and blind
     * copy fields of its two forms, and one demo account. Only these values are replaced.
     */
    private const PRESET_FORM_ADDRESSES = [
        '9040057826a1b3efdb5f46e015fb599af9387434231e8b518a61b9e81f1217b0',
        'ecffeb93c4f8f76f65bc5cefba992e4af53c5c0a90f9ee37e813559ce2413637',
        '1868f8b347024ee07ac276b6218c9d009915fa84adad8763f36602347a98457d',
        '1e68f2b8d4170758a9f9cf6df24b222a505252c862444a83fb7cb60101c5f41f',
        '892d3198d2565bb59a1a2ba0fa95d4d6903bcb09b31bf0f9e39a43e018f17a95',
    ];
    private const PRESET_ACCOUNT_ADDRESS = '858c22da0a9e42ba1916c2df0b9d9c473111b7e163afd574a9ad3b8c4598d91d';

    /** SHA-256 of the addresses in the contact texts of the demo, one of them also as a mail link. */
    private const CONTACT_ADDRESSES = [
        '892d3198d2565bb59a1a2ba0fa95d4d6903bcb09b31bf0f9e39a43e018f17a95',
        '9625c67eb0d4775ef3649872f6ee4a6a5118dbb8e4d21845bee0c82164dda21c',
        'cbe128ed2d89111d2ed2cf3e80851f5c1c0c22633daf29063ecd05ac4f61e37a',
    ];

    private string $projectDir = '';

    public function setProjectDir(string $projectDir): void
    {
        $this->projectDir = rtrim($projectDir, '/');
    }

    public function importSchema(): void
    {
        $file = $this->platformFile('schema.sql');
        if ($file === null) {
            parent::importSchema();

            return;
        }

        $this->importSchemaFile($file, 'ezcontentobject');
    }

    public function importData(): void
    {
        $file = $this->platformFile('data.sql');
        if ($file === null) {
            parent::importData();
            $this->replacePresetAddresses();
            $this->updateTablesToInstalledKernel();

            return;
        }

        $this->importDataFile($file, 'ezcontentobject');
        $this->updateTablesToInstalledKernel();
    }

    /**
     * Brings the tables of the demo to the version of the installed legacy kernel, with the kernel's own update files.
     *
     * The demo has the tables of Exponential 6.0.0. The files follow one another (6.0.0 to 6.0.15, 6.0.15 to ...), so a
     * newer kernel brings what it needs itself. This runs for a new database only; an existing one is updated with the
     * kernel's upgrade commands.
     */
    private function updateTablesToInstalledKernel(): void
    {
        $directory = $this->projectDir . '/ezpublish_legacy/update/database/' . $this->db->getDatabasePlatform()->getName();
        $version = '6.0.0';
        while ($files = glob($directory . '/6.*/dbupdate-' . $version . '-*.sql')) {
            $file = end($files);
            $version = substr(basename($file, '.sql'), strlen('dbupdate-' . $version . '-'));

            $queries = $this->splitUpdateFile((string) file_get_contents($file));
            $this->output->writeln(sprintf('<info>Executing %d queries from <comment>%s</comment></info>', count($queries), $file));
            foreach ($queries as $query) {
                $this->db->exec($query);
            }
        }
    }

    /**
     * The statements of an update file. A statement ends with a semicolon at the end of a line, but not inside the
     * $$ ... $$ of a PostgreSQL block.
     *
     * @return string[]
     */
    private function splitUpdateFile(string $sql): array
    {
        $queries = [];
        $query = '';
        $inBlock = false;
        foreach (preg_split('/\R/', $sql) ?: [] as $line) {
            if (!$inBlock && preg_match('/^\s*(--.*)?$/', $line)) {
                continue;
            }

            $query .= $line . "\n";
            if (substr_count($line, '$$') % 2 === 1) {
                $inBlock = !$inBlock;
            }

            if (!$inBlock && substr(rtrim($line), -1) === ';') {
                $queries[] = trim($query);
                $query = '';
            }
        }

        if (trim($query) !== '') {
            $queries[] = trim($query);
        }

        return $queries;
    }

    /**
     * The demo forms name nobody but you@example.com, as in data/<platform>/data.sql. Nothing is left to do
     * with a release of the package that has neutral addresses itself.
     */
    private function replacePresetAddresses(): void
    {
        $fields = $this->db->executeQuery(
            "SELECT id, version, language_code, data_type_string, data_text FROM ezcontentobject_attribute
             WHERE contentobject_id IN (196, 1390) AND data_type_string IN ('ezemail', 'ezstring')"
        )->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($fields as $field) {
            if (!in_array(hash('sha256', (string) $field['data_text']), self::PRESET_FORM_ADDRESSES, true)) {
                continue;
            }

            // the recipient is an e-mail field, copy and blind copy are text lines
            $address = $field['data_type_string'] === 'ezemail' ? 'you@example.com' : '';
            $this->db->update(
                'ezcontentobject_attribute',
                ['data_text' => $address, 'sort_key_string' => $address],
                ['id' => $field['id'], 'version' => $field['version'], 'language_code' => $field['language_code']]
            );
        }

        $accounts = $this->db->executeQuery('SELECT contentobject_id, email FROM ezuser')->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($accounts as $account) {
            if (hash('sha256', (string) $account['email']) === self::PRESET_ACCOUNT_ADDRESS) {
                $this->db->update('ezuser', ['email' => 'anonymous@example.com'], ['contentobject_id' => $account['contentobject_id']]);
            }
        }

        $this->replaceContactAddresses();
    }

    private function replaceContactAddresses(): void
    {
        $texts = $this->db->executeQuery(
            "SELECT id, version, language_code, data_text FROM ezcontentobject_attribute
             WHERE data_type_string = 'ezxmltext' AND data_text LIKE '%@%'"
        )->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($texts as $text) {
            $new = $this->withExampleContact((string) $text['data_text']);
            if ($new !== $text['data_text']) {
                $this->db->update(
                    'ezcontentobject_attribute',
                    ['data_text' => $new],
                    ['id' => $text['id'], 'version' => $text['version'], 'language_code' => $text['language_code']]
                );
            }
        }

        // the table of links keeps a checksum of each link
        $links = $this->db->executeQuery("SELECT id, url FROM ezurl WHERE url LIKE 'mailto:%'")->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($links as $link) {
            $new = $this->withExampleContact((string) $link['url']);
            if ($new !== $link['url']) {
                $this->db->update('ezurl', ['url' => $new, 'original_url_md5' => md5($new)], ['id' => $link['id']]);
            }
        }
    }

    private function withExampleContact(string $text): string
    {
        return (string) preg_replace_callback(
            '/[A-Za-z0-9._+-]+@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}/',
            static function (array $match): string {
                return in_array(hash('sha256', $match[0]), self::CONTACT_ADDRESSES, true) ? 'you@example.com' : $match[0];
            },
            $text
        );
    }

    /**
     * The generated file for the database platform in use, or null on MySQL and MariaDB.
     */
    private function platformFile(string $name): ?string
    {
        $platform = $this->db->getDatabasePlatform()->getName();
        if ($platform === 'mysql') {
            return null;
        }

        $file = $this->projectDir . '/data/' . $platform . '/' . $name;
        if (!is_readable($file)) {
            throw new \RuntimeException(sprintf(
                'The cjw-exponential-media install type has no %s for the %s platform: %s does not exist.',
                $name,
                $platform,
                $file
            ));
        }

        return $file;
    }
}
