# For a tap: brew tap <account>/pwdless && brew install <account>/pwdless/pwdless
class Pwdless < Formula
  desc "Zero-prompt SSH for hosts that only accept a password, backed by the macOS Keychain"
  homepage "https://github.com/xibaia/pwdless"
  url "https://github.com/xibaia/pwdless/archive/refs/tags/v0.1.0.tar.gz"
  # Filled in when there is a tag: shasum -a 256 v0.1.0.tar.gz
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"
  license "MIT"

  # The Keychain is where pwdless keeps its passwords.
  depends_on :macos

  # install.sh puts pwdless under ~/.local/share. Homebrew keeps it in the Cellar instead; pwdless finds
  # its files relative to wherever its bin/pwdless is, which is all it needs.
  def install
    libexec.install "bin", "lib", "completions"
    bin.install_symlink libexec/"bin/pwdless"
  end

  test do
    assert_match "pwdless #{version}", shell_output("#{bin}/pwdless --version")
  end
end
