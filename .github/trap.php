<?php // Moves the client of the profiler's storage into the file that is only read with profiler_storage: redis.
$f='app/config/dev/config.yml'; $g='app/config/dev/profiler_storage/redis.yml'; $s=file_get_contents($f);
$c=preg_match('/^snc_redis:\n(    clients:\n(?:        .*\n)+)\n/m',$s,$m)?$m:exit(3);
file_put_contents($f,str_replace($m[0],'',$s)); $r=file_get_contents($g); if(substr_count($r,"snc_redis:\n")!==1)exit(4);
file_put_contents($g,str_replace("snc_redis:\n","snc_redis:\n".$m[1],$r));
$p='app/config/default_parameters.yml'; $d=file_get_contents($p); if(substr_count($d,"profiler_storage_driver: predis\n")!==1)exit(5);
file_put_contents($p,str_replace("profiler_storage_driver: predis\n","profiler_storage_driver: phpredis\n",$d));
echo file_get_contents($g);
