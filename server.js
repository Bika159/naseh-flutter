const http = require('http');
const fs = require('fs');
const path = require('path');
const url = require('url');

const server = http.createServer((req, res) => {
    const parsedUrl = url.parse(req.url);
    let pathname = parsedUrl.pathname;

    // For SPA, serve index.html for all non-file requests
    if (!pathname.includes('.')) {
        pathname = '/index.html';
    }

    const filePath = path.join(__dirname, 'build/web', pathname);

    fs.readFile(filePath, (err, data) => {
        if (err) {
            res.writeHead(404);
            res.end('Not found');
            return;
        }

        // Set content type based on extension
        const ext = path.extname(filePath);
        let contentType = 'text/html';
        switch (ext) {
            case '.js':
                contentType = 'text/javascript';
                break;
            case '.css':
                contentType = 'text/css';
                break;
            case '.json':
                contentType = 'application/json';
                break;
            case '.png':
                contentType = 'image/png';
                break;
            case '.jpg':
                contentType = 'image/jpeg';
                break;
            case '.ico':
                contentType = 'image/x-icon';
                break;
        }

        res.writeHead(200, { 'Content-Type': contentType });
        res.end(data);
    });
});

server.listen(8888, () => {
    console.log('Server running on http://localhost:8888');
});