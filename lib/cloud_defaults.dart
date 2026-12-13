const previousCloudServer =
    'https://[2409:8a55:864:d9d1:3e15:c2ff:fec2:ba]:44111';
const previousCloudServerV2 =
    'https://[2409:8a55:867:1671:3e15:c2ff:fec2:ba]:44111';
const defaultCloudServer =
    'https://[2409:8a55:860:4f11:3e15:c2ff:fec2:ba]:44111';

String resolveCloudServer(String value) =>
    value == previousCloudServer || value == previousCloudServerV2
    ? defaultCloudServer
    : value;
const bootstrapCertificate = r'''-----BEGIN CERTIFICATE-----
MIIELjCCApagAwIBAgIUSuOr5BZGdhRBDDT7WOWc2vvhN80wDQYJKoZIhvcNAQEL
BQAwFTETMBEGA1UEAwwKamlkZS1jbG91ZDAeFw0yNjEyMTAxNTU3MjFaFw0yNzEy
MTAxNTU3MjFaMBUxEzARBgNVBAMMCmppZGUtY2xvdWQwggGiMA0GCSqGSIb3DQEB
AQUAA4IBjwAwggGKAoIBgQC8Wklgg9FjUGdbmyAz+kD5s1ownKKu0BDFZzKyYxF/
698jt+9UDGyZHwHSo6NRFt0PyYJ8lYfXfaNtU0YYdgwmhkWXvINBZdPaxTBkcevR
MeXVKbqwTIJLDG5clpgqI3Wx+4UoRB5RHFpqpkA3Vd92rXqUYhf+ef3wofwzcwDl
S7sMzWzzDhkOi1x2HNiHdO1PXF1kwiGr84VbfymjJmu2T9Y+z/r6MLefkt8uM//v
b0V9jqGWXt3vBhf2ndE9wRza9qzg3wyZSwRE02KDPYbel6u/M1IxToJ/CR7kq5B+
On/kVeGxt91j7qDj7gP0UBA4ZImD/hEo3VBpyIKMDFXW9MBqbWbKbj1Yaiq3vPPo
ywc4ee8PE5cCJY019oPsBNFovPGE1RZFKiBEpdb+GFFzxI/5Z/3vHbiPop4KmTMQ
1Z/JCGunaMIY8IlPT+ji4VDQtPHXggn8JEg5+URjCgslnrr3ufs9po9b94P9d4tt
nUUGnn8JQQGQ0K1rSLCf8xcCAwEAAaN2MHQwHQYDVR0OBBYEFC2GowPS9QD7driu
D1jd9h6GEwXDMB8GA1UdIwQYMBaAFC2GowPS9QD7driuD1jd9h6GEwXDMCEGA1Ud
EQQaMBiHECQJilUIZNnRPhXC//7CALqHBLsHxRwwDwYDVR0TAQH/BAUwAwEB/zAN
BgkqhkiG9w0BAQsFAAOCAYEAT6S4Wppp2+yATae465w8PLy0OAz+W6P1/UASFnx3
dWrRs5L2yJGIs2aPLcvH6d6KiwHdv9YZ2BEetInCTXA8RiZofXHvhbD7zbjb8X2I
Vd/lGM5OGeodc9tgs313tGiB5vFlGexhW5qtrIHfgnd6PCyV08TkMDcC/s6q6PUp
zTuDSnnlBp1iGoXSfOoV5XwNnURGoeLNoO73uv95KfDC4ILMiHFEDhSB1MktCRJi
gq3MV7Kh7cUTiGKtxs3tNuZHE2e7/PCiSWE9nwjYYccbKJVj5t/EkjL0WPdY/myu
g7kMcEUvfyklo5Mu6Fqajtbsl4FkPU0erJcuOSNvbqNpVJWZrnNAIjD+DlkiUPJ6
ggG/WSKki0OEWb75Kjk7UyPP8h9b8d7pjY5ad+yRCa3g6fF+P4cszUTiygydrtlX
X8UdkivB/U7oARyGESF7V9z/V5cyxN0P7qr2jHBSr64MuY1yov+9pw45hogawjCP
MOyRtaXugqw2siOhkJNcgwkX
-----END CERTIFICATE-----
''';
