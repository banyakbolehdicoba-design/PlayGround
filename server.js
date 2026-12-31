const http=require('http'),fs=require('fs'),path=require('path');
const root=path.join(__dirname,'public');
http.createServer((req,res)=>{let p=path.join(root,(req.url==='/'?'index.html':req.url.split('?')[0].slice(1)));if(!p.startsWith(root))p=path.join(root,'index.html');fs.readFile(p,(e,d)=>{if(e){res.writeHead(404);return res.end('Not found')}const ext=path.extname(p);res.setHeader('Content-Type',{'.html':'text/html','.js':'text/javascript','.css':'text/css'}[ext]||'application/octet-stream');res.end(d)})}).listen(process.env.PORT||3002,'0.0.0.0',()=>console.log('running 3002'));
