#[tokio::main]
async fn main() -> anyhow::Result<()> {
    sqln_controller::host::run().await
}
