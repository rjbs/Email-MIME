use strict;
use warnings;
use utf8;
use Test::More;

use_ok 'Email::MIME';

my $email = Email::MIME->new(<<__MESSAGE__);
Content-Disposition: inline

Engine Engine number nine.
__MESSAGE__

isa_ok $email, 'Email::MIME';


$email->disposition_set('attachment');

is $email->header('Content-Disposition'), 'attachment', 'reset worked';

$email->filename_set( 'loco.pdf' );

like $email->header('Content-Disposition'), qr'^attachment; filename=(?:"loco\.pdf"|loco\.pdf)$', 'filename_set worked';

$email->disposition_set('inline');

like $email->header('Content-Disposition'), qr'^inline; filename=(?:"loco\.pdf"|loco\.pdf)$', 're-reset worked';

$email->filename_set(undef);

is $email->header('Content-Disposition'), 'inline', 'filename_set(undef) worked';

$email->disposition_set('attachment');

$email->filename_set('hah"ha"\'ha\\');
is $email->header('Content-Disposition'), q(attachment; filename="hah\\"ha\\"'ha\\\\");

$email->filename_set('kůň.pdf');
is $email->header('Content-Disposition'), q(attachment; filename*=UTF-8''k%C5%AF%C5%88.pdf; filename=kun.pdf);

# Check the filename of a parsed message, and that it's the same after
# disposition_set rewrites Content-Disposition and the message is parsed
# again.
sub filename_survives_disposition_set {
  my ($message, $want, $desc) = @_;

  my $email = Email::MIME->new($message);
  my $before = $email->filename;

  $email->disposition_set('inline');
  my $after = Email::MIME->new($email->as_string)->filename;

  is_deeply([ $before, $after ], [ $want, $want ], $desc);
}

# A folded filename keeps the whitespace at the fold.  (CVE-2026-120603)
filename_survives_disposition_set(
  qq{Content-Disposition: attachment; filename="a\n   b"\n\nx\n},
  "a   b",
  "a filename folded at several spaces",
);

filename_survives_disposition_set(
  qq{Content-Disposition: attachment; filename="a\r\n\tb"\r\n\r\nx\r\n},
  "a\tb",
  "a filename folded at a tab",
);

filename_survives_disposition_set(
  qq{Content-Disposition: attachment; filename="a\n\r\tb"\n\r\n\rx\n\r},
  "a\tb",
  "a filename folded at a tab, LFCR line endings",
);

filename_survives_disposition_set(
  qq{Content-Disposition: attachment; filename="} . ("a" x 30) . qq{\t} . ("b" x 20) . qq{"\n\nx\n},
  ("a" x 30) . "\t" . ("b" x 20),
  "a long filename with a tab in it",
);

# filename(1) invents a name only when the part has none.
sub forced_filename_is {
  my ($message, $want, $desc) = @_;
  is(Email::MIME->new($message)->filename(1), $want, $desc);
}

forced_filename_is(
  qq{Content-Disposition: attachment; filename="0"\n\nx\n},
  "0",
  'a Content-Disposition filename of "0"',
);

forced_filename_is(
  qq{Content-Type: text/plain; name="0"\n\nx\n},
  "0",
  'a Content-Type name of "0"',
);

# Set the filename of a part with no filename, render it, parse it again,
# and see what filename it has.
sub filename_after_set_is {
  my ($filename, $want, $desc) = @_;

  my $email = Email::MIME->new("Content-Disposition: attachment\n\nx\n");
  $email->filename_set($filename);

  is(Email::MIME->new($email->as_string)->filename, $want, $desc);
}

filename_after_set_is("0", "0", 'filename_set("0") sets a filename');
filename_after_set_is(undef, undef, "filename_set(undef) sets none");

done_testing;
