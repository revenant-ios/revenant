-- Makes the TLS test identity at run time with openssl, so that no private key is kept in the repository.
local PASSPHRASE = "revenant"

-- Writes identity.p12 into `folder` (a PKCS#12 file that SecPKCS12Import reads with the passphrase) and returns its path.
function write(folder)
    local key = path.join(folder, "identity-key.pem")
    local certificate = path.join(folder, "identity-cert.pem")
    local identity = path.join(folder, "identity.p12")
    os.vrunv("openssl", {"req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "3650", "-subj", "/CN=127.0.0.1",
                         "-keyout", key, "-out", certificate})
    os.vrunv("openssl", {"pkcs12", "-export", "-inkey", key, "-in", certificate, "-out", identity, "-passout", "pass:" .. PASSPHRASE})
    return identity
end

function write_source(folder)
    local bytes = io.readfile(write(folder), {encoding = "binary"})
    local values = {}
    for index = 1, #bytes do
        table.insert(values, tostring(bytes:byte(index)))
    end
    local source = path.join(folder, "identity.swift")
    io.writefile(source, string.format("let identityBytes: [UInt8] = [%s]\n", table.concat(values, ",")))
    return source
end
