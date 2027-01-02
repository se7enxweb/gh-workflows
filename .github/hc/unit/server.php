<?php

// A small HTTP server for the tests: prints its address, writes every request to a file, answers with one code.
// Arguments: file, code, seconds to wait before the answer. Answers all open connections, also several at a time.
list(, $log, $code, $wait) = $argv;
$server = stream_socket_server('tcp://127.0.0.1:0');
echo stream_socket_get_name($server, false), "\n";
$clients = $buffers = $head = $due = array();
while (true) {
    $read = array_merge(array($server), $clients);
    $write = $except = null;
    stream_select($read, $write, $except, 0, 50000);
    foreach ($read as $socket) {
        if ($socket === $server) {
            $client = stream_socket_accept($server);
            $clients[(int) $client] = $client;
            $buffers[(int) $client] = '';
            continue;
        }
        $id = (int) $socket;
        $data = fread($socket, 8192);
        if ('' === $data || false === $data) {
            fclose($socket);
            unset($clients[$id], $buffers[$id], $due[$id]);
            continue;
        }
        $buffers[$id] .= $data;
        if (false !== strpos($buffers[$id], "\r\n\r\n")) {
            file_put_contents($log, $buffers[$id]."\n--\n", FILE_APPEND);
            $head[$id] = 0 === strpos($buffers[$id], 'HEAD ');
            $buffers[$id] = '';
            $due[$id] = microtime(true) + $wait;
        }
    }
    foreach ($due as $id => $time) {
        if (microtime(true) >= $time) {
            // HEAD gets the length of a body as well, but no body
            fwrite($clients[$id], "HTTP/1.1 $code Answer\r\nContent-Length: 5\r\n\r\n".($head[$id] ? '' : 'hello'));
            unset($due[$id]);
        }
    }
}
