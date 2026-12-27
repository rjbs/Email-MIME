use v5.16.0;
use warnings;
use Test::More;

use Email::MIME;

# Build a multipart message as a tree: each level has the given number of
# parts, each of which is a multipart holding the next level, down to the
# last level, whose parts are text.
sub nested_multipart {
  my ($counts, $level) = @_;
  $level //= 0;

  my ($count, @rest) = @$counts;
  my $str = "Content-Type: multipart/mixed; boundary=b$level\n\n";
  for (1 .. $count) {
    $str .= "--b$level\n"
          . (@rest ? nested_multipart(\@rest, $level + 1)
                   : "Content-Type: text/plain\n\nx\n")
          . "\n";
  }

  return "$str--b$level--\n";
}

sub parse_is_refused {
  my ($message, $want_refusal, $desc) = @_;

  my $ok = eval { Email::MIME->new($message); 1 };
  my $error = $@;

  if ($want_refusal) {
    like($error, qr/more than \d+ parts/, $desc);
  } else {
    ok($ok, $desc) or diag $error;
  }
}

# $MAX_PARTS limits the parts in the whole message, not in each branch of
# it.  (CVE-2026-120616)
local $Email::MIME::MAX_PARTS = 100;

parse_is_refused(nested_multipart([ 3, 30 ]), 0, "3 x 30 parts is fine");
parse_is_refused(nested_multipart([ 4, 30 ]), 1, "4 x 30 parts is refused");
parse_is_refused(nested_multipart([ 8, 8, 8, 40 ]), 1, "8x8x8x40 refused");

# The limit is checked before the body is split, by counting delimiters.
# It must give the same answers at the boundary as counting the parts.
sub flat_multipart {
  my ($count, $empty_after) = @_;
  return "Content-Type: multipart/mixed; boundary=B\n\n"
       . ("--B\nContent-Type: text/plain\n\nx\n" x $count)
       . ("--B\n" x ($empty_after // 0))
       . "--B--\n";
}

parse_is_refused(flat_multipart(100), 0, "100 flat parts is fine");
parse_is_refused(flat_multipart(101), 1, "101 flat parts is refused");
parse_is_refused(flat_multipart(100, 1), 0, "100 parts and an empty delimiter is fine");
parse_is_refused(flat_multipart(2, 200), 1, "a long run of trailing delimiters is refused");

# parts_set reparses the message outside of new, so it must not leave the
# count behind for the next message to inherit.
for (1 .. 5) {
  my $email = Email::MIME->new(nested_multipart([ 3, 30 ]));
  $email->parts_set([ $email->subparts ]);
}

parse_is_refused(
  nested_multipart([ 3, 30 ]),
  0,
  "parts_set leaves no count behind",
);

done_testing;
