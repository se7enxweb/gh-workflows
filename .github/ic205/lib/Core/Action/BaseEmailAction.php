<?php

declare(strict_types=1);

namespace Netgen\InformationCollection\Core\Action;

use Netgen\InformationCollection\API\Action\ActionInterface;
use Netgen\InformationCollection\API\Exception\EmailNotSentException;
use Netgen\InformationCollection\API\Exception\MissingValueException;
use Netgen\InformationCollection\API\Factory\EmailContentFactoryInterface;
use Netgen\InformationCollection\API\MailerInterface;
use Netgen\InformationCollection\API\Value\DataTransfer\EmailContent;
use Netgen\InformationCollection\API\Value\Event\InformationCollected;
use Symfony\Component\Mime\Address;
use Symfony\Component\Mime\Email;
use Symfony\Component\Mime\Exception\ExceptionInterface as MimeException;

abstract class BaseEmailAction implements ActionInterface
{
    /**
     * @var \Netgen\InformationCollection\API\MailerInterface
     */
    protected $mailer;

    /**
     * @var \Netgen\InformationCollection\API\Factory\EmailContentFactoryInterface
     */
    protected $factory;

    /**
     * EmailAction constructor.
     *
     * @param \Netgen\InformationCollection\API\MailerInterface $mailer
     * @param \Netgen\InformationCollection\API\Factory\EmailContentFactoryInterface $factory
     */
    public function __construct(MailerInterface $mailer, EmailContentFactoryInterface $factory)
    {
        $this->mailer = $mailer;
        $this->factory = $factory;
    }

    /**
     * {@inheritdoc}
     */
    public function act(InformationCollected $event): void
    {
        try {
            $emailData = $this->factory->build($event);
            $this->mailer->sendEmail($this->createMessage($emailData));
        } catch (EmailNotSentException $e) {
            $this->throwException($e);
        } catch (MimeException $e) {
            $this->throwException(new EmailNotSentException('building the message', $e->getMessage()));
        } catch (MissingValueException $e) {
            // No recipient, sender or subject anywhere: no mail. The registry logs it, and the entry stays stored.
            $this->throwException(new EmailNotSentException('building the message', $e->getMessage()));
        }
    }

    abstract protected function throwException(EmailNotSentException $exception);

    private function createMessage(EmailContent $emailData): Email
    {
        $message = (new Email())
            ->from(...Address::createArray($emailData->getSender()))
            ->to(...Address::createArray($emailData->getRecipients()))
            ->subject($emailData->getSubject())
            ->html($emailData->getBody());

        foreach ($emailData->getAttachments() as $attachment) {
            $message->attachFromPath($attachment->inputUri, $attachment->fileName, $attachment->mimeType);
        }

        return $message;
    }
}
