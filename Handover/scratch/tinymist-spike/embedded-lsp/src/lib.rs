//! Spike: run tinymist's language server in-process over a byte pipe.
use std::io::{self, BufReader, Read, Write};
use std::sync::LazyLock;
use crossbeam_channel::{Receiver, Sender, unbounded};
use sync_ls::{Connection, LspBuilder, LspClientRoot, LspMessage, Message, MessageKind, transport::io_transport};
use tinymist::{RegularInit, ServerState, world::CompileFontArgs};

static RUNTIME: LazyLock<tokio::runtime::Runtime> = LazyLock::new(|| {
    tokio::runtime::Builder::new_multi_thread().enable_all().build().expect("tokio runtime")
});

struct ChannelReader { rx: Receiver<Vec<u8>>, buf: Vec<u8>, pos: usize }
impl Read for ChannelReader {
    fn read(&mut self, out: &mut [u8]) -> io::Result<usize> {
        while self.pos >= self.buf.len() {
            match self.rx.recv() { Ok(b) => { self.buf = b; self.pos = 0; } Err(_) => return Ok(0) }
        }
        let n = out.len().min(self.buf.len() - self.pos);
        out[..n].copy_from_slice(&self.buf[self.pos..self.pos + n]);
        self.pos += n;
        Ok(n)
    }
}

pub struct CallbackWriter<F: FnMut(&[u8]) + Send>(pub F);
impl<F: FnMut(&[u8]) + Send> Write for CallbackWriter<F> {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> { (self.0)(data); Ok(data.len()) }
    fn flush(&mut self) -> io::Result<()> { Ok(()) }
}

/// Starts the server on a background thread. Bytes written to the returned
/// sender are LSP input (Content-Length framed); `output` receives LSP output.
pub fn start(output: impl FnMut(&[u8]) + Send + Sync + 'static) -> Sender<Vec<u8>> {
    let (input_tx, input_rx) = unbounded::<Vec<u8>>();
    std::thread::spawn(move || {
        let reader = ChannelReader { rx: input_rx, buf: Vec::new(), pos: 0 };
        let (lsp_sender, lsp_receiver, io_threads) = io_transport(
            MessageKind::Lsp, move || BufReader::new(reader), move || CallbackWriter(output));
        let mut conn = Connection::<Message>::channel();
        conn.sender.lsp = lsp_sender;
        conn.receiver.lsp = lsp_receiver;
        let conn: Connection<LspMessage> = conn.into();
        let client = LspClientRoot::new(RUNTIME.handle().clone(), conn.sender);
        let result = ServerState::install_lsp(LspBuilder::new(
            RegularInit { client: client.weak().to_typed(), font_opts: CompileFontArgs::default(), exec_cmds: Vec::new() },
            client.weak(),
        )).build().start(conn.receiver, false);
        log::info!("embedded language server finished: {result:?}");
        drop(client);
        let _ = io_threads.join_write();
    });
    input_tx
}
