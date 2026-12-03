const vscode = require('vscode');
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');

/**
 * Qadav Language Support Extension
 * Zero-npm LSP client launching bin/qyn.exe lsp over stdio
 */
let lspProcess = null;
let diagnosticCollection = null;
let outputChannel = null;

function activate(context) {
    outputChannel = vscode.window.createOutputChannel('Qadav');
    outputChannel.appendLine('[Qadav] Extension activated.');
    diagnosticCollection = vscode.languages.createDiagnosticCollection('qadav');
    context.subscriptions.push(diagnosticCollection);

    // Register commands
    context.subscriptions.push(
        vscode.commands.registerCommand('qadav.build', () => runCompilerCommand('build')),
        vscode.commands.registerCommand('qadav.run', () => runCompilerCommand('run')),
        vscode.commands.registerCommand('qadav.typecheck', () => runCompilerCommand('check')),
        vscode.commands.registerCommand('qadav.doctor', () => runCompilerCommand('doctor'))
    );

    // Start LSP if enabled
    const config = vscode.workspace.getConfiguration('qadav');
    if (config.get('enableLsp', true)) {
        startLspServer(context);
    }
}

function getCompilerPath() {
    const config = vscode.workspace.getConfiguration('qadav');
    const configuredPath = config.get('compilerPath', 'bin/qyn_native.exe');
    if (path.isAbsolute(configuredPath)) {
        return configuredPath;
    }
    const workspaceFolders = vscode.workspace.workspaceFolders;
    if (workspaceFolders && workspaceFolders.length > 0) {
        const rootPath = workspaceFolders[0].uri.fsPath;
        const resolved = path.join(rootPath, configuredPath);
        if (fs.existsSync(resolved)) {
            return resolved;
        }
    }
    return configuredPath;
}

function sendLspMessage(msgObj) {
    if (!lspProcess || !lspProcess.stdin.writable) return;
    const body = JSON.stringify(msgObj);
    const frame = `Content-Length: ${Buffer.byteLength(body, 'utf8')}\r\n\r\n${body}`;
    lspProcess.stdin.write(frame, 'utf8');
}

function startLspServer(context) {
    const compiler = getCompilerPath();
    const lspBin = path.join(path.dirname(compiler), 'qadav_lsp.exe');
    const serverExe = fs.existsSync(lspBin) ? lspBin : compiler;
    const serverArgs = fs.existsSync(lspBin) ? [] : ['lsp'];
    outputChannel.appendLine(`[Qadav LSP] Starting Language Server via: ${serverExe}`);
    try {
        lspProcess = spawn(serverExe, serverArgs, { stdio: ['pipe', 'pipe', 'pipe'] });
        let rxBuf = '';
        lspProcess.stdout.on('data', (data) => {
            rxBuf += data.toString('utf8');
            while (true) {
                const hdrEnd = rxBuf.indexOf('\r\n\r\n');
                if (hdrEnd < 0) break;
                const m = /Content-Length:\s*(\d+)/i.exec(rxBuf.slice(0, hdrEnd));
                if (!m) break;
                const len = parseInt(m[1], 10);
                const start = hdrEnd + 4;
                if (rxBuf.length < start + len) break;
                const jsonStr = rxBuf.slice(start, start + len);
                rxBuf = rxBuf.slice(start + len);
                try {
                    const msg = JSON.parse(jsonStr);
                    if (msg.method === 'textDocument/publishDiagnostics' && msg.params) {
                        const uri = vscode.Uri.parse(msg.params.uri || '');
                        const diags = (msg.params.diagnostics || []).map(d => new vscode.Diagnostic(
                            new vscode.Range(d.range.start.line, d.range.start.character, d.range.end.line, d.range.end.character),
                            d.message, vscode.DiagnosticSeverity.Error
                        ));
                        diagnosticCollection.set(uri, diags);
                    }
                } catch (_) {}
            }
        });
        sendLspMessage({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { processId: process.pid, rootUri: null, capabilities: {} } });
        context.subscriptions.push(
            vscode.workspace.onDidOpenTextDocument(doc => {
                if (doc.languageId === 'qadav') {
                    sendLspMessage({ jsonrpc: '2.0', method: 'textDocument/didOpen', params: { textDocument: { uri: doc.uri.toString(), languageId: 'qadav', version: doc.version, text: doc.getText() } } });
                }
            }),
            vscode.workspace.onDidChangeTextDocument(e => {
                if (e.document.languageId === 'qadav') {
                    sendLspMessage({ jsonrpc: '2.0', method: 'textDocument/didChange', params: { textDocument: { uri: e.document.uri.toString(), version: e.document.version }, contentChanges: [{ text: e.document.getText() }] } });
                }
            })
        );
        lspProcess.stderr.on('data', (data) => outputChannel.appendLine(`[Qadav LSP ERR] ${data.toString()}`));
        lspProcess.on('exit', (code) => outputChannel.appendLine(`[Qadav LSP] Server exited with code: ${code}`));
    } catch (err) {
        outputChannel.appendLine(`[Qadav LSP] Failed to launch server: ${err.message}`);
    }
}

function runCompilerCommand(action) {
    const editor = vscode.window.activeTextEditor;
    const compiler = getCompilerPath();
    const docPath = editor ? editor.document.uri.fsPath : '';

    if (action === 'doctor') {
        const proc = spawn(compiler, ['doctor']);
        let out = '';
        proc.stdout.on('data', (d) => { out += d.toString(); });
        proc.on('close', () => {
            outputChannel.appendLine(out);
            outputChannel.show(true);
        });
        return;
    }

    if (!docPath) {
        vscode.window.showErrorMessage('No active Qadav (.ydv) file open in editor.');
        return;
    }

    if (action === 'check') {
        const proc = spawn(compiler, ['check', docPath]);
        proc.stdout.on('data', (d) => outputChannel.appendLine(d.toString()));
        proc.on('close', (code) => {
            if (code === 0) {
                vscode.window.showInformationMessage('Qadav: Typecheck passed with 0 errors.');
            } else {
                vscode.window.showErrorMessage('Qadav: Typecheck failed.');
            }
        });
    } else if (action === 'build') {
        const outExe = docPath.replace(/\.ydv$/, '.exe');
        const proc = spawn(compiler, ['build', docPath, '-o', outExe]);
        proc.stdout.on('data', (d) => outputChannel.appendLine(d.toString()));
        proc.on('close', (code) => {
            if (code === 0) {
                vscode.window.showInformationMessage(`Qadav: Built standalone executable ${path.basename(outExe)}`);
            } else {
                vscode.window.showErrorMessage('Qadav: Build failed.');
            }
        });
    } else if (action === 'run') {
        const outExe = docPath.replace(/\.ydv$/, '.exe');
        const buildProc = spawn(compiler, ['build', docPath, '-o', outExe]);
        buildProc.on('close', (code) => {
            if (code === 0) {
                const runProc = spawn(outExe, []);
                runProc.stdout.on('data', (d) => outputChannel.appendLine(d.toString()));
                runProc.on('close', () => outputChannel.show(true));
            } else {
                vscode.window.showErrorMessage('Qadav: Build before run failed.');
            }
        });
    }
}

function deactivate() {
    if (lspProcess) {
        lspProcess.kill();
        lspProcess = null;
    }
}

module.exports = {
    activate,
    deactivate
};