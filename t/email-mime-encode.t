use strict;
use warnings;
use utf8;
use Test::More;
use Time::HiRes ();

BEGIN {
  plan skip_all => 'Email::Address::XS is required for this test' unless eval { require Email::Address::XS };
}

BEGIN {
  use_ok('Email::MIME::Encode');
}

is(
  Email::MIME::Encode::maybe_mime_encode_header('To', '"Name ☺" <user@host>'),
  '=?UTF-8?B?TmFtZSDimLo=?= <user@host>',
  'Email::MIME::Encode::maybe_mime_encode_header works without "use Email::MIME::Header"'
);

# The timing cases here compare a large input to one twice its size.  Linear
# code takes about twice as long on the larger one; quadratic code takes about
# four times as long.  We fail if it takes more than three times as long.
sub runs_in_linear_time {
  my ($code, $n, $desc) = @_;

  SKIP: {
    skip "timing tests run only when AUTHOR_TESTING is set", 1
      unless $ENV{AUTHOR_TESTING};

    my $time = sub {
      my ($size) = @_;
      my $start = Time::HiRes::time();
      $code->($size);
      return Time::HiRes::time() - $start;
    };

    $time->($n); # warm up
    my $small = $time->($n);
    my $large = $time->($n * 2);

    cmp_ok($large, '<', 3 * $small + 0.05, $desc)
      or diag sprintf "size %d: %.3fs; size %d: %.3fs", $n, $small, 2*$n, $large;
  }
}

# (CVE-2026-120606)
runs_in_linear_time(
  sub { Email::MIME::Encode::_needs_mime_encode("x" . (" " x $_[0]) . "y") },
  40_000,
  "_needs_mime_encode on a long run of spaces",
);

done_testing;
