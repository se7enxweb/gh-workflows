<?php

/*
 * This file is part of the FOSHttpCache package.
 *
 * (c) FriendsOfSymfony <http://friendsofsymfony.github.com/>
 *
 * For the full copyright and license information, please view the LICENSE
 * file that was distributed with this source code.
 */

namespace FOS\HttpCache\Tests\Unit\ProxyClient;

use FOS\HttpCache\Exception\ExceptionCollection;
use FOS\HttpCache\ProxyClient\Varnish;
use Guzzle\Http\Client;
use PHPUnit\Framework\TestCase;

/**
 * Sends real requests to small servers of its own: with Guzzle up to PHP 7.4, with curl directly from PHP 8.0 on.
 */
class CurlTest extends TestCase
{
    private $servers = array();

    /**
     * @after
     */
    public function stopServers()
    {
        foreach ($this->servers as $server) {
            proc_terminate($server['process']);
            proc_close($server['process']);
            unlink($server['log']);
        }
        $this->servers = array();
    }

    public function testWhoSends()
    {
        $this->assertSame(PHP_VERSION_ID >= 80000, $this->sendsWithCurl(new Varnish(array('127.0.0.1'), 'fos.lo')));
        $this->assertFalse($this->sendsWithCurl(new Varnish(array('127.0.0.1'), 'fos.lo', new Client())), 'A client of the application is used on every version of PHP');
    }

    public function testEveryRequestReachesEveryServer()
    {
        $a = $this->startServer(200);
        $b = $this->startServer(200);
        $varnish = new Varnish(array($a, $b), 'fos.lo');

        $this->assertSame(2, $varnish->purge('/one')->ban(array('X-Tag' => 'a|b'))->flush());
        foreach (array($a, $b) as $server) {
            $requests = $this->received($server, 2);
            $this->assertCount(2, $requests);
            sort($requests);
            $this->assertStringStartsWith("BAN / HTTP/1.1\r\n", $requests[0]);
            $this->assertHeader('X-Tag: a|b', $requests[0]);
            $this->assertHeader('X-Url: .*', $requests[0]);
            $this->assertStringStartsWith("PURGE /one HTTP/1.1\r\n", $requests[1]);
            $this->assertHeader('Host: fos.lo', $requests[1]);
        }
        $this->assertSame(0, $varnish->flush(), 'Nothing is sent a second time');
    }

    public function testServersAreAskedInParallel()
    {
        $varnish = new Varnish(array($this->startServer(200, 2), $this->startServer(200, 2), $this->startServer(200, 2)), 'fos.lo');
        $start = microtime(true);
        $varnish->purge('/')->flush();
        $this->assertLessThan(4, microtime(true) - $start);
    }

    public function testOneOfTwoServersIsDown()
    {
        $down = $this->freeAddress();
        $up = $this->startServer(200);
        $varnish = new Varnish(array($down, $up), 'fos.lo');

        $exceptions = $this->flushAndCatch($varnish->purge('/page'));
        $this->assertCount(1, $exceptions);
        $this->assertInstanceOf('\FOS\HttpCache\Exception\ProxyUnreachableException', $exceptions->getFirst());
        $this->assertNotFalse(strpos($exceptions->getFirst()->getMessage(), '127.0.0.2'), $exceptions->getFirst()->getMessage());
        $this->assertCount(1, $this->received($up, 1), 'The other server still gets its request');
    }

    public function errorCodes()
    {
        return array(array(404), array(405), array(500));
    }

    /**
     * @dataProvider errorCodes
     */
    public function testAnswerWithAnError($code)
    {
        $varnish = new Varnish(array($this->startServer($code), $this->startServer(200)), 'fos.lo');
        $exceptions = $this->flushAndCatch($varnish->purge('/page'));
        $this->assertCount(1, $exceptions);
        $this->assertInstanceOf('\FOS\HttpCache\Exception\ProxyResponseException', $exceptions->getFirst());
        $this->assertNotFalse(strpos($exceptions->getFirst()->getMessage(), (string) $code), $exceptions->getFirst()->getMessage());
    }

    public function testRefresh()
    {
        $server = $this->startServer(200);
        $varnish = new Varnish(array($server), 'fos.lo');
        $varnish->refresh('/page')->flush();
        $requests = $this->received($server, 1);
        $this->assertStringStartsWith("GET /page HTTP/1.1\r\n", $requests[0]);
        $this->assertHeader('Cache-Control: no-cache', $requests[0]);
    }

    public function testHeadDoesNotWaitForABody()
    {
        $server = $this->startServer(200);
        $client = new HeadClient(array($server), 'fos.lo');
        $start = microtime(true);
        $this->assertSame(1, $client->head('/page')->flush());
        $this->assertLessThan(3, microtime(true) - $start);
        $requests = $this->received($server, 1);
        $this->assertStringStartsWith("HEAD /page HTTP/1.1\r\n", $requests[0]);
    }

    public function testHeaderWithoutValue()
    {
        if (PHP_VERSION_ID < 80000) {
            $this->markTestSkipped('Guzzle sends the requests before PHP 8.0');
        }
        $server = $this->startServer(200);
        $varnish = new Varnish(array($server), 'fos.lo');
        $varnish->purge('/page', array('X-Empty' => '', 'X-Zero' => '0'))->flush();
        $requests = $this->received($server, 1);
        $this->assertHeader('X-Empty:', $requests[0]);
        $this->assertHeader('X-Zero: 0', $requests[0]);
    }

    public function testServerThatNeverAnswers()
    {
        if (PHP_VERSION_ID < 80000) {
            $this->markTestSkipped('The limits are for requests sent with curl directly');
        }
        $varnish = new Varnish(array($this->startServer(200, 60)), 'fos.lo');
        $start = microtime(true);
        $exceptions = $this->flushAndCatch($varnish->purge('/page'));
        $seconds = microtime(true) - $start;
        $this->assertInstanceOf('\FOS\HttpCache\Exception\ProxyUnreachableException', $exceptions->getFirst());
        $this->assertGreaterThan(Varnish::TIMEOUT - 1, $seconds);
        $this->assertLessThan(Varnish::TIMEOUT + 3, $seconds);
    }

    private function flushAndCatch(Varnish $varnish)
    {
        try {
            $varnish->flush();
        } catch (ExceptionCollection $exceptions) {
            return $exceptions;
        }
        $this->fail('Should have aborted with an exception');
    }

    private function assertHeader($line, $request)
    {
        $this->assertContains($line, array_map('trim', explode("\r\n", $request)), $request);
    }

    private function sendsWithCurl(Varnish $varnish)
    {
        $property = new \ReflectionProperty('\FOS\HttpCache\ProxyClient\AbstractProxyClient', 'sendWithCurl');
        if (PHP_VERSION_ID < 80100) {
            $property->setAccessible(true);
        }

        return $property->getValue($varnish);
    }

    private function freeAddress()
    {
        $socket = stream_socket_server('tcp://127.0.0.2:0');
        $address = stream_socket_get_name($socket, false);
        fclose($socket);

        return $address;
    }

    private function startServer($code, $wait = 0)
    {
        $log = tempnam(sys_get_temp_dir(), 'fos');
        $process = proc_open(
            'exec '.escapeshellarg(PHP_BINARY).' '.escapeshellarg(__DIR__.'/Fixtures/server.php').' '.escapeshellarg($log).' '.(int) $code.' '.(int) $wait,
            array(1 => array('pipe', 'w')),
            $pipes
        );
        $address = trim(fgets($pipes[1]));
        $this->servers[$address] = array('process' => $process, 'log' => $log, 'pipe' => $pipes[1]);

        return $address;
    }

    private function received($address, $count)
    {
        for ($i = 0; $i < 50; ++$i) {
            $requests = array_filter(explode("\n--\n", file_get_contents($this->servers[$address]['log'])));
            if (count($requests) >= $count) {
                break;
            }
            usleep(100000);
        }

        return array_values($requests);
    }
}

class HeadClient extends Varnish
{
    public function head($url)
    {
        $this->queueRequest('HEAD', $url);

        return $this;
    }
}
