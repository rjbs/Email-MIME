use v5.16.0;
use warnings;
use Test::More;

use Email::MIME;

# Content-Type, Content-Transfer-Encoding, and the other structured MIME
# headers are used as they appear, not RFC 2047 decoded first.
# (CVE-2026-120608)

sub decoded_body_is {
  my ($message, $want, $desc) = @_;
  is(Email::MIME->new($message)->body, $want, $desc);
}

# Rebuild every multipart part of a message with parts_set, as code that
# edits a message in walk_parts might, then report the content types of the
# top-level message's subparts.
sub subpart_types_after_rebuild_are {
  my ($message, $want, $desc) = @_;

  my $email = Email::MIME->new($message);
  $email->walk_parts(sub {
    my ($part) = @_;
    $part->parts_set([ $part->subparts ]) if $part->subparts;
  });

  my $reparsed = Email::MIME->new($email->as_string);
  is_deeply([ map {; $_->content_type } $reparsed->subparts ], $want, $desc);
}

decoded_body_is(
  "Content-Type: text/html\n"
  . "Content-Transfer-Encoding: =?us-ascii?Q?base64?=\n"
  . "\n<a href=x>click</a>\n",
  "<a href=x>click</a>\n",
  "an encoded-word CTE is not decoded and used",
);

subpart_types_after_rebuild_are(
  qq{Content-Type: multipart/mixed; boundary="=?us-ascii?Q?A?="\n\n}
  . qq{--=?us-ascii?Q?A?=\nContent-Type: text/plain\n\n}
  . qq{benign\n--A\nContent-Type: application/octet-stream\n\nMZ\n}
  . qq{--=?us-ascii?Q?A?=--\n},
  [ 'text/plain' ],
  "an encoded-word boundary is not decoded by parts_set",
);

# Call body_str_set on a parsed message, and match the error it throws
# against a pattern.  Throwing no error counts as an empty error.
sub body_str_set_error_like {
  my ($message, $want, $desc) = @_;

  my $email = Email::MIME->new($message);
  my $ok = eval { $email->body_str_set("caf\x{e9}\n"); 1 };

  like($ok ? '' : $@, $want, $desc);
}

body_str_set_error_like(
  qq{Content-Type: text/plain; charset="=?us-ascii?Q?UTF-8?="\n\nx\n},
  qr/Unknown encoding/,
  "body_str_set doesn't decode an encoded-word charset",
);

done_testing;
