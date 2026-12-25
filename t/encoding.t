use strict;
use warnings;
use Test::More;

use_ok 'Email::MIME';

for my $encode ('7bit', '7bit; foo') {
  my $email = Email::MIME->new(<<__MESSAGE__);
Content-Transfer-Encoding: $encode
Content-Type: text/plain

Hello World!
I like you!
__MESSAGE__

  is $email->body, qq[Hello World!\nI like you!\n], 'plain works';
  is $email->body_raw, qq[Hello World!\nI like you!\n], 'plain raw works';
  is $email->header('Content-Transfer-Encoding'), $encode, 'plain encoding works';
}

my $email = Email::MIME->new(<<__MESSAGE__);
Content-Transfer-Encoding: 7bit
Content-Type: text/plain

Hello World!
I like you!
__MESSAGE__

is $email->body, qq[Hello World!\nI like you!\n], 'plain works';
is $email->body_raw, qq[Hello World!\nI like you!\n], 'plain raw works';
is $email->header('Content-Transfer-Encoding'), '7bit', 'plain encoding works';

$email->encoding_set('base64');

is $email->body, qq[Hello World!\nI like you!\n], 'base64 works';

is(
  $email->body_raw,
  qq[SGVsbG8gV29ybGQhCkkgbGlrZSB5b3UhCg==\x0d\x0a],
  'base64 raw works',
);

is(
  $email->header('Content-Transfer-Encoding'),
  'base64',
  'base64 encoding works',
);

$email->encoding_set('binary');

is(
  $email->body,
  qq[Hello World!\nI like you!\n],
  'binary works',
);

is(
  $email->body_raw,
  qq[Hello World!\nI like you!\n],
  'binary raw works',
);

is(
  $email->header('Content-Transfer-Encoding'),
  'binary',
  'binary encoding works',
);

my $long_line = 'Long line! ' x 100;

$email->encoding_set('quoted-printable');
$email->body_set(<<__MESSAGE__);
$long_line
__MESSAGE__

my $qp_expect = qq{Long line! Long line! Long line! Long line! Long line! Long line! Long line=
! Long line! Long line! Long line! Long line! Long line! Long line! Long li=
ne! Long line! Long line! Long line! Long line! Long line! Long line! Long =
line! Long line! Long line! Long line! Long line! Long line! Long line! Lon=
g line! Long line! Long line! Long line! Long line! Long line! Long line! L=
ong line! Long line! Long line! Long line! Long line! Long line! Long line!=
 Long line! Long line! Long line! Long line! Long line! Long line! Long lin=
e! Long line! Long line! Long line! Long line! Long line! Long line! Long l=
ine! Long line! Long line! Long line! Long line! Long line! Long line! Long=
 line! Long line! Long line! Long line! Long line! Long line! Long line! Lo=
ng line! Long line! Long line! Long line! Long line! Long line! Long line! =
Long line! Long line! Long line! Long line! Long line! Long line! Long line=
! Long line! Long line! Long line! Long line! Long line! Long line! Long li=
ne! Long line! Long line! Long line! Long line! Long line! Long line! Long =
line! Long line! Long line! Long line! Long line!=20\x0d\x0a};

$qp_expect =~ s/=\n/=\x0d\x0a/g;

is(
  $email->body,
  qq[$long_line\x0d\x0a],
  'quoted-printable + body_set works'
);

is(
  $email->body_raw,
  $qp_expect,
  'quoted-printable + body_set raw works',
);

is(
  $email->header('Content-Transfer-Encoding'),
  'quoted-printable',
  'quoted-printble + body_set encoding works',
);

{
  my $qp_part = Email::MIME->create(
      attributes => {
          encoding => "quoted-printable",
          charset  => "US-ASCII",
      },
      body_str => 'Hello World!',
  );

  # mycrlf = LF & parts_multipart & quoted-printable
  {
    my $email = Email::MIME->new("Subject: LF\x0a\x0abody");
    is $email->{mycrlf}, "\x0a";

    $email->parts_add([$qp_part]);

    is( ($email->parts)[1]->body_raw, "Hello World!=\x0d\x0a" );
    is( ($email->parts)[1]->body_str, "Hello World!" );
  }

  # mycrlf = CRLF & parts_multipart & quoted-printable
  {
    my $email = Email::MIME->new("Subject: CRLF\x0d\x0a\x0d\x0abody");
    is $email->{mycrlf}, "\x0d\x0a";

    $email->parts_add([$qp_part]);

    is( ($email->parts)[1]->body_raw, "Hello World!=\x0d\x0a" );
    is( ($email->parts)[1]->body_str, "Hello World!" );
  }
}

# Parse a part with the given Content-Transfer-Encoding and an encoded body,
# then set its body and see what body and body_raw give.
sub body_set_roundtrips {
  my ($cte, $want_raw, $desc) = @_;

  my $email = Email::MIME->new(
    "Content-Transfer-Encoding: $cte\nContent-Type: text/plain\n\naGk=\n"
  );

  my $ok = eval { $email->body_set("hello\n"); 1 };

  subtest $desc => sub {
    ok($ok, "body_set succeeds") or diag $@;
    is($email->body, "hello\n", "body is what we set");
    is($email->body_raw, $want_raw, "body_raw is encoded");
  };
}

body_set_roundtrips('base64', "aGVsbG8K\r\n", "plain base64");
body_set_roundtrips('base64 ', "aGVsbG8K\r\n", "trailing space");
body_set_roundtrips('base64; foo=bar', "aGVsbG8K\r\n", "a parameter");
body_set_roundtrips('base64 ; foo', "aGVsbG8K\r\n", "space before a parameter");

done_testing;
