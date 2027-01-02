<?php
// A mail with an uploaded file waits in the queue on disk, the upload is gone: what happens to it and to the others?
namespace eZ\Publish\Core\FieldType\BinaryFile { class Value { public $inputUri; public $fileName; public $mimeType; } }
namespace {
error_reporting(E_ALL & ~E_DEPRECATED);
require 'vendor/autoload.php';
spl_autoload_register(function ($c) { $f = 'src/' . str_replace('\\', '/', substr($c, strlen('Netgen\\Bundle\\InformationCollectionBundle\\'))) . '.php'; if (is_file($f)) { require $f; } });
use Netgen\Bundle\InformationCollectionBundle\Mailer\Mailer;
use Netgen\Bundle\InformationCollectionBundle\Value\EmailData;
function say($t) { echo '@@@ PHP ' . PHP_MAJOR_VERSION . '.' . PHP_MINOR_VERSION . '|' . $t . "\n"; }
class Sink implements Swift_Transport {
    public $got = [];
    public function isStarted() { return true; } public function start() {} public function stop() {} public function ping() { return true; }
    public function registerPlugin(Swift_Events_EventListener $p) {}
    public function send(Swift_Mime_SimpleMessage $m, &$f = null) { $s = $m->toString(); $this->got[] = $m->getSubject() . (strpos($s, base64_encode('the file')) !== false ? ' with the file' : ''); return 1; }
}
function mail1(Mailer $mailer, $subject, $file = null) {
    $a = null;
    if ($file) { $v = new eZ\Publish\Core\FieldType\BinaryFile\Value(); $v->inputUri = $file; $v->fileName = 'application.pdf'; $a = [$v]; }
    $mailer->createAndSendMessage(new EmailData('one@example.com', 'site@example.com', $subject, 'Hello', $a));
}
// sent directly
$sink = new Sink(); $up = tempnam('/tmp', 'php'); file_put_contents($up, 'the file');
mail1(new Mailer(new Swift_Mailer($sink)), 'direct', $up); say('sent directly: ' . implode(', ', $sink->got));
// queued on disk; the upload is gone when the request ends
mkdir('q'); $spool = new Swift_FileSpool('q'); $mailer = new Mailer(new Swift_Mailer(new Swift_SpoolTransport($spool)));
mail1($mailer, 'file', $up); for ($i = 1; $i <= 9; ++$i) { mail1($mailer, 'other' . $i); }
unlink($up);
$n = function () { return count(glob('q/*.message')) . ' waiting, ' . count(glob('q/*.sending')) . ' stuck'; };
say('queued: ' . $n());
foreach (['first run', 'second run', 'third run, 15 minutes later', 'fourth run', 'fifth run, another 15 minutes later'] as $run) {
    $sink = new Sink(); if (strpos($run, '15')) { sleep(2); $spool->recover(1); } else { $spool->recover(); }
    if (strpos($run, 'another')) { mail1($mailer, 'new1'); mail1($mailer, 'new2'); mail1($mailer, 'new3'); }
    try { $spool->flushQueue($sink); $e = 'ends normally'; } catch (Throwable $x) { $e = 'STOPS with ' . get_class($x) . ': ' . preg_replace('~/tmp/\S+~', '(path)', $x->getMessage()); }
    say("$run $e; sent " . count($sink->got) . '; then ' . $n());
}
}
