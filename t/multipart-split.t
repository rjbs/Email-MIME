use v5.16.0;
use warnings;
use Test::More;

use Email::MIME;

# Give a message and the parts we expect it to split into, each as a pair of
# [ content type, decoded body ].  A part with no Content-Type gives undef.
sub subparts_are {
  my ($message, $want, $desc) = @_;

  my @got = map {; [ scalar $_->header_raw('Content-Type'), $_->body ] }
            Email::MIME->new($message)->subparts;

  is_deeply(\@got, $want, $desc);
}

# A part with no headers starts with a blank line, and keeps its body.
# (CVE-2026-120604)
subparts_are(
  "Content-Type: multipart/mixed; boundary=B\r\n\r\n"
  . "--B\r\n\r\nPAYLOAD\r\n--B--\r\n",
  [ [ undef, "PAYLOAD" ] ],
  "part with no headers, CRLF line endings",
);

subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\n"
  . "--B\n\nPAYLOAD\n--B\nContent-Type: text/plain\n\nhi\n--B--\n",
  [ [ undef, "PAYLOAD" ], [ 'text/plain', "hi" ] ],
  "part with no headers, LF line endings, followed by a part with headers",
);

# Only space and tab may pad a delimiter line.  (CVE-2026-120609)
subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\n"
  . "--B\nContent-Type: text/plain\n\nbefore\n--B\x0c\nafter\n--B--\n",
  [ [ 'text/plain', "before\n--B\x0c\nafter" ] ],
  "a form feed after the boundary does not make a delimiter",
);

subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\n"
  . "--B \t\nContent-Type: text/plain\n\nhi\n--B--\t\n",
  [ [ 'text/plain', "hi" ] ],
  "space and tab may pad a delimiter",
);

# A bare CR ends a line, so a delimiter may follow one.  (CVE-2026-120615)
subparts_are(
  "Content-Type: multipart/mixed; boundary=B\r\n\r\n"
  . "--B\r\nContent-Type: text/plain\r\n\r\nhello\r"
  . "--B\r\nContent-Type: application/octet-stream\r\n\r\nMZ\r\n"
  . "--B--\r\n",
  [ [ 'text/plain', "hello" ], [ 'application/octet-stream', "MZ" ] ],
  "a delimiter after a bare CR is found",
);

# Email::Simple also accepts LFCR as a line ending, so we must, too.
subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\r\n\r"
  . "--B\n\rContent-Type: application/pdf\n\r\n\rPDF\n\r"
  . "--B\n\r\n\rPAYLOAD\n\r"
  . "--B--\n\r",
  [ [ 'application/pdf', "PDF" ], [ undef, "PAYLOAD" ] ],
  "LFCR line endings",
);

# A folded boundary keeps the whitespace at the fold.  (CVE-2026-120603)
subparts_are(
  "Content-Type: multipart/mixed; boundary=\"foo\r\n\tbar\"\r\n\r\n"
  . "--foo\tbar\r\nContent-Type: text/plain\r\n\r\nhi\r\n"
  . "--foo\tbar--\r\n",
  [ [ 'text/plain', "hi" ] ],
  "a boundary folded at a tab",
);

subparts_are(
  "Content-Type: multipart/mixed; boundary=\"foo\n\r\tbar\"\n\r\n\r"
  . "--foo\tbar\n\rContent-Type: text/plain\n\r\n\rhi\n\r"
  . "--foo\tbar--\n\r",
  [ [ 'text/plain', "hi" ] ],
  "a boundary folded at a tab, LFCR line endings",
);

subparts_are(
  "Content-Type: multipart/mixed;\n boundary=\"foo\n   bar\"\n\n"
  . "--foo   bar\nContent-Type: text/plain\n\nhi\n"
  . "--foo bar\nContent-Type: text/html\n\nhidden\n"
  . "--foo   bar--\n",
  [ [ 'text/plain', "hi\n--foo bar\nContent-Type: text/html\n\nhidden" ] ],
  "a boundary folded at several spaces",
);

# Change a Content-Type parameter of a parsed message, then parse the result
# again, so we see whether the rebuilt header still matches the body.
sub subparts_after_attribute_set_are {
  my ($message, $want, $desc) = @_;

  my $email = Email::MIME->new($message);
  $email->content_type_attribute_set(format => 'flowed');

  my @got = map {; [ scalar $_->header_raw('Content-Type'), $_->body ] }
            Email::MIME->new($email->as_string)->subparts;

  is_deeply(\@got, $want, $desc);
}

subparts_after_attribute_set_are(
  "Content-Type: multipart/mixed; boundary=\"foo\n\tbar\"\n\n"
  . "--foo\tbar\nContent-Type: text/plain\n\nhi\n--foo\tbar--\n",
  [ [ 'text/plain', "hi" ] ],
  "rebuilding Content-Type keeps a boundary folded at a tab",
);

{
  # Long enough that the rebuilt header is folded.
  my $boundary = ("a" x 20) . "\t" . ("b" x 14);

  subparts_after_attribute_set_are(
    qq{Content-Type: multipart/mixed; boundary="$boundary"\n\n}
    . "--$boundary\nContent-Type: text/plain\n\nhi\n--$boundary--\n",
    [ [ 'text/plain', "hi" ] ],
    "rebuilding a long Content-Type keeps a tab in its boundary",
  );
}

# Without a closing delimiter, the last part runs to the end of the body, so
# its last line ending is part of its body.
subparts_are(
  "Content-Type: multipart/mixed; boundary=B\r\n\r\n"
  . "--B\r\nContent-Type: text/plain\r\n\r\none\r\n"
  . "--B\r\nContent-Type: text/plain\r\n\r\ntwo\r\n",
  [ [ 'text/plain', "one" ], [ 'text/plain', "two\r\n" ] ],
  "no closing delimiter",
);

subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\n"
  . "--B\nContent-Type: text/plain\n\none\n"
  . "--B\nContent-Type: text/plain\n\ntwo\n"
  . "--B\n",
  [ [ 'text/plain', "one" ], [ 'text/plain', "two" ] ],
  "no closing delimiter, but a final delimiter",
);

# Everything before the first delimiter is the preamble, even when it holds
# a colon or looks like a part's header.
subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\n"
  . "Note: this is a preamble\n"
  . "--B\nContent-Type: text/plain\n\nhi\n--B--\n",
  [ [ 'text/plain', "hi" ] ],
  "a preamble with a colon in it",
);

subparts_are(
  "Content-Type: multipart/mixed; boundary=B\n\n"
  . "Content-Type: text/html\n\nignored\n"
  . "--B\n\nhello\n--B--\n",
  [ [ undef, "hello" ] ],
  "a preamble that looks like a part",
);

done_testing;
